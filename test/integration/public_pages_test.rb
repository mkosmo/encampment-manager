require "test_helper"

class PublicPagesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "visitors can log in from the landing page and reach both policies" do
    get root_path
    assert_response :success
    assert_wing_neutral
    assert_select "footer .disclosure", text: /18 United States Code Section 2511/
    assert_select "footer span", text: "Civil Air Patrol"
    assert_select "form[action=?][method=post]", user_session_path do
      assert_select "label[for=user_email]", text: "CAPID or email address"
      assert_select "input[name='user[email]'][type=text][autocomplete=username][required]"
      assert_select "input[name='user[password]'][required]"
      assert_select "label[for=user_remember_me]", text: "Remember me"
      assert_select "label[for=totp]", text: "Verification code (if enrolled)" do
        assert_select "small", text: "(if enrolled)"
      end
      assert_select "#code-help", count: 0
      assert_select "input#totp[name='user[otp_attempt]'][type=text][autocomplete=one-time-code][maxlength='32']:not([required])"
    end
    assert_select "a[href=?]", new_user_password_path
    assert_select "a[href=?]", role_assignments_path, count: 0
    [ privacy_path, terms_path ].each { |path| assert_select "footer a[href=?]", path }

    [ privacy_path, terms_path ].each do |path|
      get path
      assert_response :success
      assert_wing_neutral
      assert_select "footer .disclosure", count: 0
      assert_select "article h1"
      assert_select "header a[href=?]", root_path, text: "Sign in"
    end
  end

  test "account help forms use the correct Devise endpoints" do
    [ [ new_user_password_path, user_password_path ],
      [ new_user_confirmation_path, user_confirmation_path ],
      [ new_user_unlock_path, user_unlock_path ] ].each do |path, endpoint|
      get path
      assert_response :success
      assert_wing_neutral
      assert_select "form[action=?][method=post] input[type=email]", endpoint
      assert_select "a[href=?]", new_user_session_path
    end
  end

  test "failed sign-in displays a dismissible alert" do
    post user_session_path, params: { user: { email: "unknown@example.org", password: "wrong" } }
    assert_select "[role=alert] button[aria-label='Dismiss message']"
  end

  test "signed-in users can read the policies and return to their dashboard" do
    sign_in users(:one)
    get terms_path
    assert_response :success
    assert_select "footer .disclosure", count: 1
    assert_select "nav a[href=?]", events_path
    assert_select "form[action=?]", destroy_user_session_path
    get root_path
    assert_wing_neutral
    assert_select "h1", text: "Events"
    assert_select "nav a[href=?]", role_assignments_path, count: 0
    assert_select "nav details", count: 0
    assert_select "header a[href=?]", user_security_path
  end

  test "activity directors only see People under Admin without additional roles" do
    director = Person.create!(local_name: "Director")
    users(:one).update!(person: director)
    sign_in users(:one)
    unit = CAPWATCH::Organization.create!(name: "Example", orgid: "101")
    Event.create!(organization: unit, activity_director: director, name: "Training")
    get events_path
    assert_select "nav details" do
      assert_select "summary", text: "Admin"
      assert_select "a", count: 1
      assert_select "a[href=?]", people_path, text: "People"
    end
  end

  private
    def assert_wing_neutral
      assert_no_match(/Texas Wing|TXWG/i, response.body)
    end
end
