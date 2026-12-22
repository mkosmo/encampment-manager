require "test_helper"

class SessionLifetimeTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @user.update!(password: "example-password")
  end

  test "idle timeout slides on activity but not background polling" do
    login
    travel 5.hours
    get events_path
    assert_response :success
    travel 5.hours
    get events_path, headers: { "X-Background-Poll" => "1" }
    assert_response :success
    travel 1.hour
    get events_path
    assert_expired
  end

  test "ordinary sessions expire at 18 hours even when active" do
    login
    3.times do
      travel 5.hours
      get events_path
      assert_response :success
    end
    travel 3.hours
    get events_path
    assert_expired
  end

  test "remembered sessions slide for seven days on active requests only" do
    login(remember: true)
    original = cookies["remember_user_token"]
    assert_predicate original, :present?
    travel 6.days
    get events_path
    assert_response :success
    renewed = cookies["remember_user_token"]
    assert_not_equal original, renewed
    travel 6.days
    get events_path, headers: { "X-Background-Poll" => "1" }
    assert_response :success
    assert_equal renewed, cookies["remember_user_token"]
    travel 1.day
    get events_path
    assert_expired
  end

  test "restoring a remembered login renews its cookie and sign out revokes it" do
    login(remember: true)
    original = cookies["remember_user_token"]
    travel 6.days
    open_session do |browser|
      browser.cookies["remember_user_token"] = original
      browser.get events_path
      browser.assert_response :success
      renewed = browser.cookies["remember_user_token"]
      assert_not_equal original, renewed
      browser.delete destroy_user_session_path
      open_session do |other|
        other.cookies["remember_user_token"] = renewed
        other.get events_path
        other.assert_redirected_to new_user_session_path
      end
    end
  end

  private
    def assert_expired
      assert_nil session["warden.user.user.key"]
      # Devise retries the requested URL after clearing a timed-out session.
      follow_redirect! if response.location == events_url
      assert_redirected_to new_user_session_path
    end

    def login(remember: false)
      post user_session_path, params: { user: { email: @user.email, password: "example-password", remember_me: remember ? "1" : "0" } }
      assert_redirected_to root_path
    end
end
