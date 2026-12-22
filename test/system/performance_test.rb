require "application_system_test_case"

class PerformanceSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "a sysop can isolate an action and refresh without losing filters" do
    user = users(:one)
    user.update!(person: Person.create!(local_name: "Operator"), otp_required_for_login: true, otp_secret: User.generate_otp_secret)
    user.person.role_assignments.create!(scope_type: "global", role: "sysop")
    sign_in user
    sample = { requests: 2, total_ms: 50, histogram: { 200 => 1, 300 => 1 }, p95_ms: 30, max_ms: 30, mean_db_ms: 5, errors: 0 }
    record = WebPerformanceSample.create!(recorded_at: 1.minute.ago, worker: "14 · abc123", seconds: 60,
      db_waiting: 0, routes: { "EventsController#show" => sample, "MealsController#show" => sample })
    visit admin_performance_path
    assert_selector "tbody tr", count: 2
    click_link "EventsController#show"
    assert_selector "tbody tr", count: 1
    assert_selector "select[name='route'] option:checked", visible: :all, text: "EventsController#show"
    record.update!(routes: { "EventsController#show" => sample.merge(total_ms: 480, histogram: { 1800 => 1, 3000 => 1 }, max_ms: 300, p95_ms: 300) })
    page.execute_script("document.dispatchEvent(new Event('visibilitychange'))")
    assert_selector "tbody td", text: "240.0 ms", wait: 6
    assert_selector "dd", text: "180.0 ms"
    assert_selector "[data-percentile-trend-target=readout]", text: "p95 300.0 ms"
    find("input[type=range]").send_keys(:home)
    assert_selector "[data-percentile-trend-target=readout]", text: "No percentile data"
    page.current_window.resize_to(375, 850)
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
  ensure
    page.current_window.resize_to(1400, 1400)
  end
end
