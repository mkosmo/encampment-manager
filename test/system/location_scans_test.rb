require "application_system_test_case"

class LocationScansTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "scan successive attendees without leaving the missing list" do
    user = users(:one)
    user.update!(person: Person.create!(local_name: "Director"), otp_required_for_login: true, otp_secret: User.generate_otp_secret)
    sign_in user
    unit = CAPWATCH::Organization.create!(orgid: "115", name: "Wing")
    event = Event.create!(name: "Camp", organization: unit, activity_director: user.person)
    %w[01234 05678].each do |code|
      event.staff_assignments.create!(department: "Operations", person: Person.create!(capid: code, local_name: "Member #{code}"))
    end
    event.event_departments.create!(name: "Retired department")
    30.times { |i| event.staff_assignments.create!(person: user.person, department: "Training Squadron #{i}") }
    Accountability::Roster.new(event).freeze!
    event.update!(accountability_phase: "active")
    event.attendees.each { |a| a.update!(status: "present") unless a.person == user.person }
    visit event_accountability_path(event)
    click_link "Location scans"
    page.current_window.resize_to(1280, 850)
    form = find("#location").find(:xpath, "ancestor::form")
    assert_operator form.native.rect.height, :<=, 135
    page.current_window.resize_to(375, 850)
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
    fill_in "Location", with: "Career fair"
    check "Senior staff"
    assert_no_selector "input[name='departments[]']", visible: true
    find("summary", text: "Staff departments").click
    assert_no_text "Retired department"
    fill_in "Find a department", with: "unknown"
    assert_text "No matching departments"
    fill_in "Find a department", with: "oper"
    check "Operations"
    assert_text "1 selected"
    click_button "Clear all"
    assert_unchecked_field "Operations"
    check "Operations"
    fill_in "Find a department", with: ""
    assert_text "Training Squadron 0"
    [ 1280, 375 ].each do |width|
      page.current_window.resize_to(width, 850)
      button = find_button("Apply").native.rect
      assert_operator button.height, :<=, 54
      assert_operator button.width, :<, 160 if width > 1000
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
    end
    click_button "Apply"
    click_link "Not scanned (2)"
    assert_selector "input[type=hidden][name=view][value=missing]", visible: :all
    assert_text "Career fair · Operations · Senior staff"
    input = find("#scan_code")
    input.send_keys("01234", :enter)
    input.send_keys("05678", :enter)
    assert_text "Saved 01234"
    assert_text "Saved 05678"
    assert_text "Not scanned (0)", wait: 6
    assert_field "scan_code", with: ""
  ensure
    page.current_window.resize_to(1400, 1400)
  end
end
