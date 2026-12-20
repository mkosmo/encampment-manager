require "test_helper"

class AccountHelpTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    AccountHelp::STORE.clear
    @user = users(:one)
  end

  test "password requests share a cooldown across browsers, address spelling and proxy headers" do
    perform_enqueued_jobs do
      request_help(user_password_path)
      assert_equal 1, ActionMailer::Base.deliveries.size
      token = @user.reload.reset_password_token
      assert_predicate token, :present?
      notice = flash[:notice]

      open_session do |browser|
        browser.post user_password_path, params: { user: { email: "  #{@user.email.upcase} " } },
          headers: { "X-Forwarded-For" => "192.0.2.4", "X-Real-IP" => "192.0.2.5" }
        browser.assert_redirected_to new_user_session_path
        assert_equal notice, browser.flash[:notice]
      end
      assert_equal token, @user.reload.reset_password_token
      request_help(user_password_path, "missing@example.test")
      assert_equal notice, flash[:notice]
      request_help(user_password_path, [ @user.email ])
      assert_equal notice, flash[:notice]
      assert_equal 1, ActionMailer::Base.deliveries.size
      request_help(user_password_path, users(:two).email)
      assert_equal 2, ActionMailer::Base.deliveries.size
    end
  end

  test "all three forms share the hourly budget without replacing tokens when limited" do
    @user.update_columns(confirmed_at: nil, locked_at: Time.current)
    perform_enqueued_jobs do
      [ user_confirmation_path, user_unlock_path, user_password_path ].each do |path|
        assert_difference -> { ActionMailer::Base.deliveries.size }, 1 do
          2.times { request_help(path) }
        end
      end
      tokens = @user.reload.attributes.slice("reset_password_token", "unlock_token", "confirmation_token")
      assert tokens.values.all?(&:present?)
      travel 2.minutes
      [ user_password_path, user_unlock_path, user_confirmation_path ].each { |path| request_help(path) }
      assert_equal 3, ActionMailer::Base.deliveries.size
      assert_equal tokens, @user.reload.attributes.slice(*tokens.keys)
      travel 1.hour
      request_help(user_password_path)
      assert_equal 4, ActionMailer::Base.deliveries.size
    end
  end

  test "confirmation aliases share the account cooldown and stale queued requests expire" do
    @user.update_columns(unconfirmed_email: "pending@example.org")
    assert_enqueued_jobs 1, only: AccountHelpJob do
      request_help(user_confirmation_path, "PENDING@example.org")
      request_help(user_confirmation_path)
    end
    travel 16.minutes
    perform_enqueued_jobs
    assert_empty ActionMailer::Base.deliveries
  end

  test "requests that cannot send instructions do not consume the password budget" do
    assert_no_enqueued_jobs only: AccountHelpJob do
      request_help(user_unlock_path)
      request_help(user_confirmation_path)
      request_help(user_password_path, "unknown@example.org")
    end
    assert_enqueued_jobs 3, only: AccountHelpJob do
      4.times do
        request_help(user_password_path)
        travel 61.seconds
      end
    end
    @user.update!(password: "replacement-password")
    perform_enqueued_jobs
    assert_empty ActionMailer::Base.deliveries
  end

  private
    def request_help(path, email = @user.email)
      post path, params: { user: { email: email } }
      assert_response :see_other
      assert_redirected_to new_user_session_path
    end
end
