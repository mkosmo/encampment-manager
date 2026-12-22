require "test_helper"

class AuthenticationTest < ActionDispatch::IntegrationTest
  test "only successful login tracking is attributed to the authenticated user" do
    user = users(:one)
    user.update!(password: "example-password")
    post user_session_path, params: { user: { email: user.email, password: "wrong" } }
    assert_nil user.versions.last.whodunnit
    post user_session_path, params: { user: { email: user.email, password: "example-password", remember_me: "1" } }
    tracking = user.versions.reload.select { |v| v.changeset.key?("sign_in_count") || v.changeset.key?("remember_created_at") }
    assert_not_empty tracking
    assert tracking.all? { |version| version.whodunnit == user.id.to_s }
  end

  test "Devise sign-in and recovery and the health check remain public" do
    [ new_user_session_path, new_user_password_path, new_user_confirmation_path, new_user_unlock_path, "/up" ].each do |path|
      get path
      assert_response :success
    end
  end

  test "a linked account accepts either its full CAPID or account email" do
    member = CAPWATCH::Member.create!(capid: "001")
    user = users(:one)
    user.update!(person: Person.create!(capwatch_member: member), password: "example-password")

    [ " 001 ", " #{user.email.upcase} " ].each do |identifier|
      post user_session_path, params: { user: { email: identifier, password: "example-password" } }
      assert_equal user.id, session["warden.user.user.key"].first.first
      delete destroy_user_session_path
      assert_nil session["warden.user.user.key"]
    end
  end

  test "CAPID requires an exact account link and a valid password" do
    member = CAPWATCH::Member.create!(capid: "001")
    CAPWATCH::Member.create!(capid: "002")
    user = users(:one)
    user.update!(person: Person.create!(capwatch_member: member), password: "example-password")

    %w[1 002 999].each do |identifier|
      post user_session_path, params: { user: { email: identifier, password: "example-password" } }
      assert_nil session["warden.user.user.key"]
    end
    assert_difference -> { user.reload.failed_attempts }, 1 do
      post user_session_path, params: { user: { email: "001", password: "incorrect" } }
      assert_nil session["warden.user.user.key"]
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

    login[:user][:email] = "001"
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
