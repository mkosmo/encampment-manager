require "test_helper"

class ApplicationControllerTest < ActionController::TestCase
  include Devise::Test::ControllerHelpers

  class ProtectedController < ApplicationController
    def index
      skip_authorization
      skip_policy_scope
      render plain: PaperTrail.request.whodunnit
    end
  end

  tests ProtectedController

  setup do
    @routes = ActionDispatch::Routing::RouteSet.new
    @routes.draw { get "/protected", to: "application_controller_test/protected#index" }
  end

  test "anonymous visitors must sign in" do
    get :index
    assert_redirected_to Rails.application.routes.url_helpers.new_user_session_path
  end

  test "authenticated requests attribute changes to the current user" do
    # Run the Warden callbacks that initialize the absolute session lifetime.
    warden.set_user(users(:one), scope: :user)
    get :index
    assert_response :success
    assert_equal users(:one).id, response.body
  end
end
