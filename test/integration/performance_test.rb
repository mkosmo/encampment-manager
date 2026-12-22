require "test_helper"

class PerformanceTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @user = users(:one)
    @user.update!(person: Person.create!(local_name: "Operator"), otp_required_for_login: true, otp_secret: User.generate_otp_secret)
    @grant = @user.person.role_assignments.create!(scope_type: "global", role: "sysop")
  end

  test "both endpoints require an MFA enrolled sysop, including after revocation" do
    get admin_performance_path
    assert_redirected_to new_user_session_path
    sign_in @user
    get events_path
    assert_select "a[href=?]", admin_performance_path, text: "Performance"
    get admin_performance_path
    assert_response :success
    assert_includes response.headers["Cache-Control"], "no-store"
    assert_select "h2", "No matching samples"
    @user.update!(otp_required_for_login: false, otp_secret: nil)
    get admin_performance_path
    assert_redirected_to new_two_factor_path
    @grant.destroy!
    @user.update!(otp_required_for_login: true, otp_secret: User.generate_otp_secret)
    @user.person.role_assignments.create!(scope_type: "global", role: "admin")
    sign_in @user
    [ {}, { live: 1 } ].each do |filters|
      get admin_performance_path(filters)
      assert_response :forbidden
    end
  end

  test "averages and percentiles are weighted by request count, and filters apply to charts and actions" do
    sign_in @user
    sample("worker-a", "Events#show", 10, 50, 1)
    sample("worker-b", "Events#show", 2, 350, 0)
    sample("worker-a", "Meals#show", 2, 25, 0, at: 2.hours.ago)
    report = WebPerformanceReport.new({})
    assert_equal 100, report.summary.average
    assert_equal 350, report.summary.p95
    assert_equal 1, report.summary.errors
    assert_equal 12, report.timeline.sum(&:requests)
    get admin_performance_path
    assert_response :success
    assert_select "td", "100.0 ms"
    assert_select "[data-performance-target=metrics] svg[role=img]", count: 3
    assert_select "[data-percentile-trend-target=readout]", /p95 350.0 ms/
    assert_select "tbody tr", count: 1
    assert_select "a", "PID worker-b"
    get admin_performance_path(minutes: 360, sort: "requests", worker: "worker-a", route: "Meals#show", live: 1)
    assert_response :success
    assert_select "tbody th", "Meals#show"
    assert_select "td", "25.0 ms"
    assert_not_includes response.body, "Events#show"
    assert_not_includes response.body, "worker-b"
    assert_select "form", count: 0
  end

  test "nearest ranks merge repeated durations across actions, workers and minutes" do
    sign_in @user
    sample("a", "Events#show", 50, 1.2, 0)
    sample("b", "Events#show", 40, 10, 0, at: 10.minutes.ago)
    sample("b", "Meals#show", 5, 15.1, 0)
    sample("a", "Meals#show", 4, 200, 0)
    sample("a", "Meals#show", 1, 900, 0)
    report = WebPerformanceReport.new(sort: "p95")
    assert_equal({ 50 => 1.2, 90 => 10, 95 => 15.1, 99 => 200 }, report.summary.percentiles)
    assert_equal "Meals#show", report.actions.first.first
    assert_equal 10, WebPerformanceReport.new(route: "Events#show").summary.p95
    assert_equal 200, WebPerformanceReport.new(worker: "a").summary.p95
    get admin_performance_path(sort: "p95")
    assert_select "dd", text: "15.1 ms"
    assert_select "dd", text: "200.0 ms"
  end

  test "legacy samples suppress incomplete percentiles but preserve other metrics" do
    sign_in @user
    sample("new", "Events#show", 2, 10, 0)
    sample("old", "Meals#show", 3, 20, 0)
    old = WebPerformanceSample.find_by!(worker: "old")
    old.update!(routes: old.routes.transform_values { |row| row.except("histogram") })
    report = WebPerformanceReport.new(sort: "p95")
    assert_nil report.summary.p95
    assert_equal 16, report.summary.average
    assert_equal 10, report.actions.first.last.p95
    get admin_performance_path(sort: "p95")
    assert_select "p", /Some samples lack/
    assert_select "td", text: "—", count: 4
  end

  test "prune only removes expired samples" do
    sample("old", "Events#show", 1, 100, 0, at: 25.hours.ago)
    sample("current", "Events#show", 1, 100, 0)
    WebPerformanceSample.prune
    assert_equal "current", WebPerformanceSample.sole.worker
  end

  private
    def sample(worker, route, requests, average, errors, at: 2.minutes.ago)
      WebPerformanceSample.create!(worker: worker, recorded_at: at, seconds: 60, rss_kib: 131072, db_waiting: 2,
        routes: { route => { requests: requests, total_ms: average * requests, histogram: { (average * 10).round => requests }, p95_ms: average,
          max_ms: average, mean_db_ms: 10, errors: errors } })
    end
end
