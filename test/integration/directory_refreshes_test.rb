require "test_helper"

class DirectoryRefreshesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper

  setup do
    @user = users(:one)
    @user.update!(person: Person.create!(local_name: "Operator"), otp_required_for_login: true, otp_secret: User.generate_otp_secret)
    @grant = @user.person.role_assignments.create!(scope_type: "global", role: "sysop")
  end

  test "guests, unenrolled operators and admins without sysop cannot trigger a refresh" do
    configure_download
    assert_no_enqueued_jobs only: CAPWATCH::SyncJob do
      post admin_capwatch_path
      assert_redirected_to new_user_session_path
      @user.update!(otp_required_for_login: false, otp_secret: nil)
      sign_in @user
      post admin_capwatch_path
      assert_redirected_to new_two_factor_path
      @grant.destroy!
      @user.person.role_assignments.create!(scope_type: "global", role: "admin")
      @user.update!(otp_required_for_login: true, otp_secret: User.generate_otp_secret)
      sign_in @user
      get events_path
      assert_select "a[href=?]", admin_capwatch_path, count: 0
      get admin_capwatch_path
      assert_response :forbidden
      post admin_capwatch_path
      assert_response :forbidden
    end
  end

  test "missing credentials prevent queueing" do
    sign_in @user
    get admin_capwatch_path
    assert_select "button", text: "Refresh CAPWATCH now", count: 0
    assert_no_enqueued_jobs only: CAPWATCH::SyncJob do
      post admin_capwatch_path
      assert_redirected_to admin_capwatch_path
      assert_match /credentials/, flash[:alert]
    end
  end

  test "a sysop can queue a single forced sync without changing schedule settings" do
    configure_download
    sign_in @user
    get events_path
    assert_select "a[href=?]", admin_capwatch_path, text: "CAPWATCH"
    CAPWATCH::Snapshot.create!(archive: "hidden-archive", downloaded_at: Time.current, counts: { member: 1234, organization: 10 })
    [ false, true ].each do |enabled|
      setting = Setting.put("capwatch.enabled", enabled)
      get admin_capwatch_path
      assert_response :success
      assert_includes response.headers["Cache-Control"], "no-store"
      assert_select "dd", text: "1,234"
      assert_select "button", text: "Refresh CAPWATCH now"
      assert_not_includes response.body, "hidden-archive"
      assert_not_includes response.body, "secret-password"
      assert_enqueued_with(job: CAPWATCH::SyncJob, args: [ { force: true } ]) do
        post admin_capwatch_path
      end
      assert_redirected_to admin_capwatch_path
      assert_match /queued/, flash[:notice]
      assert_equal enabled.to_s, setting.reload.value
    end
  end

  private
    def configure_download
      Setting.put("capwatch.username", "example", secret: true)
      Setting.put("capwatch.password", "secret-password", secret: true)
    end
end
