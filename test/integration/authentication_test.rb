require "test_helper"

class AuthenticationTest < ActionDispatch::IntegrationTest
  test "Devise sign-in and recovery and the health check remain public" do
    [ new_user_session_path, new_user_password_path, new_user_confirmation_path, new_user_unlock_path, "/up" ].each do |path|
      get path
      assert_response :success
    end
  end

  test "self-registration routes are absent" do
    routes = Rails.application.routes
    assert_raises(ActionController::RoutingError) { routes.recognize_path("/users/sign_up", method: :get) }
    assert_raises(ActionController::RoutingError) { routes.recognize_path("/users", method: :post) }
  end
end
