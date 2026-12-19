require "test_helper"

class UserSecurityTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @user = users(:one)
    @user.update!(password: "existing-password", person: Person.create!(local_name: "Member"))
    sign_in @user
    @params = { current_password: "existing-password", password: "new-password", password_confirmation: "new-password" }
  end

  test "user security offers password changes and MFA" do
    get user_security_path
    assert_response :success
    assert_select "h1", text: "User security"
    assert_select "a[href=?]", edit_user_security_path, text: "Change password"
    assert_select "a[href=?]", new_two_factor_path
    get edit_user_security_path
    assert_response :success
    assert_includes response.headers["Cache-Control"], "no-store"
    assert_select "input[autocomplete=current-password]"
    assert_select "input[autocomplete=new-password]", count: 2
    assert_select "input[name=current_otp], label[for=totp], #current-code-help", count: 0
  end

  test "changes only the current password, audits the actor and invalidates old sessions" do
    old = User.serialize_into_session(@user)
    patch user_security_path, params: @params.merge(user_id: users(:two).id, account_state: "disabled")
    assert_redirected_to user_security_path
    follow_redirect!
    assert_response :success
    assert @user.reload.valid_password?("new-password")
    assert_not @user.valid_password?("existing-password")
    assert_nil User.serialize_from_session(*old)
    version = @user.versions.detect { |v| v.whodunnit == @user.id && v.changeset.key?("password_changed_at") }
    assert version
    assert_no_match(/encrypted_password|existing-password|new-password/, [ version.object, version.object_changes ].join)
  end

  test "rejects incorrect password, short password and missing or mismatched confirmation" do
    [ { current_password: "wrong" }, { password: "short", password_confirmation: "short" },
      { password_confirmation: nil }, { password_confirmation: "a-different-password" } ].each do |invalid|
      patch user_security_path, params: @params.merge(invalid)
      assert_response :unprocessable_content
      assert_select "[role=alert]"
      assert_select "input[type=password][value]", count: 0
      assert @user.reload.valid_password?("existing-password")
    end
  end

  test "enrolled users must verify their second factor and keep it enabled" do
    @user.update!(otp_secret: User.generate_otp_secret, otp_required_for_login: true)
    get edit_user_security_path
    assert_select "label[for=totp]", text: "Current verification code"
    assert_select "input#totp[name=current_otp][required]"
    assert_select "#current-code-help"
    patch user_security_path, params: @params
    assert_response :unprocessable_content
    assert @user.reload.valid_password?("existing-password")
    code = @user.current_otp
    patch user_security_path, params: @params.merge(current_otp: code)
    assert_redirected_to user_security_path
    assert @user.reload.valid_password?("new-password")
    assert @user.otp_required_for_login?
    assert_not @user.validate_and_consume_otp!(code)
  end

  test "required enrollment takes precedence over changing the password" do
    @user.person.role_assignments.create!(role: "admin", scope_type: "global")
    patch user_security_path, params: @params
    assert_redirected_to new_two_factor_path
    assert @user.reload.valid_password?("existing-password")
  end
end
