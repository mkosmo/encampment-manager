require "test_helper"

class TwoFactorTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @person = Person.create!(local_name: "Staff")
    @user = users(:one)
    @password = "example-password"
    @user.update!(person: @person, password: @password)
  end

  test "a new admin must enroll before reading or changing app data" do
    sign_in @user
    get root_path
    assert_response :success
    @person.role_assignments.create!(scope_type: "global", role: "admin")
    get events_path
    assert_redirected_to new_two_factor_path
    post events_path, params: { event: { name: "Blocked", orgid: "1" } }
    assert_redirected_to new_two_factor_path
    get privacy_path
    assert_response :success
    get new_two_factor_path
    assert_response :success
    assert_select "img[alt='Authenticator setup QR code'][src^='data:image/png']"
    assert_select "input[name=current_otp], label[for=totp], #current-code-help", count: 0
    assert_select "input[name=otp_attempt][required]"
    assert_select "a[href=?]", role_assignments_path, count: 0
    assert_includes response.headers["Cache-Control"], "no-store"
    secret = css_select("code").first.text
    otp = ROTP::TOTP.new(secret).now
    old_session = User.serialize_into_session(@user)
    post two_factor_path, params: { current_password: @password, otp_attempt: otp }
    assert_response :success
    assert_select "li", count: 5
    assert @user.reload.otp_required_for_login?
    assert_nil User.serialize_from_session(*old_session)
    assert_not @user.validate_and_consume_otp!(otp)
    assert_not_includes @user.otp_secret_before_type_cast, secret
    assert_not_includes @user.serializable_hash.keys, "otp_secret"
    assert_not_includes @user.serializable_hash.keys, "otp_backup_codes"
    @user.versions.each do |version|
      assert_no_match(/otp_secret|otp_backup_codes|consumed_timestep/, [ version.object, version.object_changes ].join)
    end
    get events_path
    assert_response :success
    delete two_factor_path
    assert_response :forbidden
  end

  test "enrollment rejects incorrect or missing verification" do
    sign_in @user
    get new_two_factor_path
    post two_factor_path, params: { current_password: @password, otp_attempt: "wrong" }
    assert_redirected_to new_two_factor_path
    travel 11.minutes do
      post two_factor_path, params: { current_password: @password, otp_attempt: "123456" }
    end
    assert_not @user.reload.otp_required_for_login?
    assert_nil @user.otp_secret
  end

  test "enrolled CAPID and email sign-ins require a fresh second factor" do
    CAPWATCH::Member.create!(capid: "001")
    @person.update!(capid: "001")
    enroll
    login(@user.email)
    assert_nil session["warden.user.user.key"]
    login("001", "wrong")
    assert_nil session["warden.user.user.key"]
    code = @user.current_otp
    login("001", code)
    assert session["warden.user.user.key"]
    delete destroy_user_session_path
    login(@user.email, code)
    assert_nil session["warden.user.user.key"]
    login(@user.email, @codes.first)
    assert session["warden.user.user.key"]
    delete destroy_user_session_path
    login(@user.email, @codes.first)
    assert_nil session["warden.user.user.key"]
    assert_equal 4, @user.reload.otp_backup_codes.size
  end

  test "replacing a device requires the existing factor and rotates the recovery codes" do
    enroll
    sign_in @user
    old_secret = @user.otp_secret
    get new_two_factor_path
    assert_select "input[name=current_otp][required]"
    assert_select "label[for=totp]", text: "Current verification code"
    secret = css_select("code").first.text
    credentials = { current_password: @password, otp_attempt: ROTP::TOTP.new(secret).now }
    post two_factor_path, params: credentials
    assert_redirected_to new_two_factor_path
    assert_equal old_secret, @user.reload.otp_secret
    post two_factor_path, params: credentials.merge(current_otp: @codes.first)
    assert_response :success
    assert_equal secret, @user.reload.otp_secret
    assert_not @user.validate_and_consume_otp!(@codes.last)
  end

  test "optional users can disable with password and second factor" do
    enroll
    sign_in @user
    get two_factor_path
    assert_redirected_to user_security_path
    follow_redirect!
    assert_response :success
    delete two_factor_path, params: { current_password: @password, current_otp: "wrong" }
    assert @user.reload.otp_required_for_login?
    delete two_factor_path, params: { current_password: @password, current_otp: @user.current_otp }
    assert_not @user.reload.otp_required_for_login?
    assert_nil @user.otp_secret
    assert_empty @user.otp_backup_codes
  end

  test "only enrolled global admins can edit policy and changes apply immediately" do
    enroll
    sign_in @user
    get two_factor_rules_path
    assert_response :forbidden
    patch two_factor_rules_path, params: { required: [ "" ] }
    assert_response :forbidden
    @person.role_assignments.create!(scope_type: "global", role: "admin")
    get two_factor_rules_path
    assert_response :success
    assert_select "input[type=checkbox][checked]", count: 6
    patch two_factor_rules_path, params: { required: [ "", "event:viewer" ], current_password: @password, current_otp: "bad" }
    assert @user.two_factor_required?
    patch two_factor_rules_path, params: { required: [ "", "event:viewer" ], current_password: @password,
      current_otp: @user.current_otp }
    assert_redirected_to two_factor_rules_path
    assert_equal [ "event:viewer" ], TwoFactorRules.required
    assert_not @user.two_factor_required?
    assert @user.reload.otp_required_for_login?
  end

  test "remember me requires successful MFA and restores access until the factor changes" do
    enroll
    credentials = { email: @user.email, password: @password, remember_me: "1" }
    post user_session_path, params: { user: credentials }
    assert_nil cookies["remember_user_token"]

    assert_redirected_to user_verification_path
    post user_verification_path, params: { otp_attempt: @user.current_otp }
    token = cookies["remember_user_token"]
    assert_predicate token, :present?
    open_session do |browser|
      browser.cookies["remember_user_token"] = token
      browser.get events_path
      browser.assert_response :success
      assert_equal @user.id, browser.session["warden.user.user.key"].first.first
    end

    assert @user.disable_two_factor(password: @password, code: @codes.first)
    open_session do |browser|
      browser.cookies["remember_user_token"] = token
      browser.get events_path
      browser.assert_redirected_to new_user_session_path
    end
  end

  test "password resets cannot skip the second factor" do
    enroll
    token, digest = Devise.token_generator.generate(User, :reset_password_token)
    @user.update!(reset_password_token: digest, reset_password_sent_at: Time.current)
    put user_password_path, params: { user: { reset_password_token: token, password: "updated-password",
      password_confirmation: "updated-password" } }
    assert @user.reload.valid_password?("updated-password")
    assert_nil session["warden.user.user.key"]
  end

  test "the password step cannot sign in an enrolled user even with an inline code" do
    enroll
    post user_session_path, params: { user: { email: @user.email, password: @password, otp_attempt: @user.current_otp } }
    assert_redirected_to user_verification_path
    assert_nil session["warden.user.user.key"]
    assert_equal 0, @user.reload.failed_attempts
    follow_redirect!
    assert_select "form[action=?] input#totp[autocomplete=one-time-code][required]", user_verification_path
    assert_select "input[type=password]", count: 0
    assert_includes response.headers["Cache-Control"], "no-store"
    get events_path
    assert_redirected_to new_user_session_path
  end

  test "verification requires a recent password step and an active account" do
    enroll
    verify = lambda do
      post user_verification_path, params: { otp_attempt: @codes.first }
      assert_redirected_to new_user_session_path
      assert_nil session["warden.user.user.key"]
    end
    verify.call
    login(@user.email)
    travel(6.minutes) { verify.call }
    login(@user.email)
    delete user_verification_path
    assert_redirected_to new_user_session_path
    verify.call
    login(@user.email)
    @user.update!(password: "changed-password")
    verify.call
    @user.update!(password: @password)
    login(@user.email)
    @user.update!(account_state: "disabled")
    verify.call
    assert_equal 5, @user.reload.otp_backup_codes.size
  end

  test "an incorrect code counts against lockout and can be retried" do
    enroll
    login(@user.email, "wrong")
    assert_response :unprocessable_content
    assert_equal 1, @user.reload.failed_attempts
    assert_nil session["warden.user.user.key"]
    post user_verification_path, params: { otp_attempt: @codes.first }
    assert session["warden.user.user.key"]
    assert_nil session[:pending_login]
    assert_equal 0, @user.reload.failed_attempts
  end

  private
    def enroll
      @codes = @user.generate_otp_backup_codes!
      @user.update!(otp_secret: User.generate_otp_secret, otp_required_for_login: true)
    end

    def login(identifier, code = nil)
      post user_session_path, params: { user: { email: identifier, password: @password } }
      assert_redirected_to user_verification_path
      post user_verification_path, params: { otp_attempt: code } if code
    end
end
