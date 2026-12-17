require "test_helper"

class AuthenticationTest < ActionDispatch::IntegrationTest
  test "Devise sign-in and recovery and the health check remain public" do
    [ new_user_session_path, new_user_password_path, new_user_confirmation_path, new_user_unlock_path, "/up" ].each do |path|
      get path
      assert_response :success
    end
  end

  test "roster removal ends a session and blocks valid passwords until the member returns" do
    member = CAPWATCH::Member.create!(capid: "001")
    user = users(:one)
    user.update!(person: Person.create!(capwatch_member: member), password: "example-password")
    login = { user: { email: user.email, password: "example-password" } }
    post user_session_path, params: login
    assert session["warden.user.user.key"]

    member.delete
    get new_user_session_path
    assert_nil session["warden.user.user.key"]
    post user_session_path, params: login
    assert_nil session["warden.user.user.key"]

    CAPWATCH::Member.create!(capid: "001")
    post user_session_path, params: login
    assert session["warden.user.user.key"]
  end

  test "self-registration routes are absent" do
    routes = Rails.application.routes
    assert_raises(ActionController::RoutingError) { routes.recognize_path("/users/sign_up", method: :get) }
    assert_raises(ActionController::RoutingError) { routes.recognize_path("/users", method: :post) }
  end
end
