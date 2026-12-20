require "application_system_test_case"

class SignInTest < ApplicationSystemTestCase
  test "enrolled users enter the verification code on its own screen" do
    user = users(:one)
    user.update!(password: "example-password", otp_secret: User.generate_otp_secret, otp_required_for_login: true)

    visit root_path
    assert_no_field "Verification code"
    fill_in "CAPID or email address", with: user.email
    fill_in "Password", with: "example-password"
    click_button "Sign in"

    assert_text "Verify your sign-in"
    assert_no_field "Password"
    fill_in "Verification code", with: user.current_otp
    click_button "Verify and sign in"
    assert_selector "h1", text: "Events"
  end
end
