require "application_system_test_case"

class EventPermissionsBrowserTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "event tools and management menu fit desktop and mobile screens" do
    user = users(:one)
    user.update!(person: Person.create!(local_name: "Director"), otp_required_for_login: true, otp_secret: User.generate_otp_secret)
    user.person.role_assignments.create!(scope_type: "global", role: "admin")
    sign_in user
    wing = CAPWATCH::Organization.create!(orgid: "10", name: "Texas Wing HQ", region: "SWR", wing: "TX", unit: "001")
    event = Event.create!(name: "Texas Wing Winter Encampment 2026", organization: wing, activity_director: user.person,
      start_date: "2026-12-27", end_date: "2027-01-02", registration_zone_url: "https://example.org/register")
    original = page.current_window.size
    visit event_path(event)
    [ 360, 1280 ].each do |width|
      page.current_window.resize_to(width, 900)
      assert_link "Accountability"
      assert_link "Student roster"
      assert_link "Housing", href: event_housing_path(event)
      assert_link "Logistics"
      assert_no_link "Edit event"
      page.save_screenshot(Rails.root.join("tmp/event-tools-#{width}.png")) if ENV["EVENT_SCREENSHOTS"]
      toggle = find("summary", text: "Manage event")
      toggle.click
      within("article nav details") { assert_no_link "Housing" }
      assert_link "Permissions"
      assert_link "Edit event"
      assert_link "Staff accounts"
      assert_link "Event organizations"
      assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")
      toggle.send_keys(:escape)
      assert_no_selector "article nav details[open]"
    end
  ensure
    page.current_window.resize_to(*original) if original
  end

  test "select matching staff across positions and grant access to the group" do
    user = users(:one)
    user.update!(person: Person.create!(local_name: "Director"))
    sign_in user
    wing = CAPWATCH::Organization.create!(orgid: "10", name: "Test Wing")
    event = Event.create!(name: "Winter", organization: wing, activity_director: user.person)
    staff = Person.create!(local_name: "Jordan Example")
    event.staff_assignments.create!(person: staff, department: "Support")
    event.staff_assignments.create!(person: staff, title: "Deputy")
    visit event_permissions_path(event)
    click_link "Groups"
    fill_in "Group name", with: "Executive"
    click_button "Save group"
    fill_in "Find staff", with: "support deputy"
    assert_no_selector "label", text: "Activity director"
    click_button "Select matches"
    assert_text "1 selected"
    click_button "Add selected"
    assert_text "Members (1)"
    find("input[role=combobox]").fill_in with: "Sign in attendees"
    find("[role=option]", text: "Sign in attendees").click
    select "Entire event", from: "Coverage"
    click_button "Assign to group"
    assert_text "Group permissions (1)"
    assert EventAccess.new(event, staff).allows?("sign_in")
    refute EventAccess.new(event, staff).allows?("override_sign_in")
  end

  test "assign an individual permission, confirm its source and revoke it" do
    user = users(:one)
    user.update!(person: Person.create!(local_name: "Director"))
    sign_in user
    wing = CAPWATCH::Organization.create!(orgid: "10", name: "Test Wing")
    event = Event.create!(name: "Winter", organization: wing, activity_director: user.person)
    staff = Person.create!(local_name: "Jordan Example")
    event.staff_assignments.create!(person: staff)
    visit event_path(event)
    find("summary", text: "Manage event").click
    within("article nav details") { click_link "Permissions" }
    find("summary", text: "Assign permissions").click
    fill_in "Find recipients", with: "person jordan"
    assert_no_selector "input[name='recipients[]'][value=staff]"
    find("label", text: /Person · Jordan Example/).click
    assert_text "1 selected"
    within("form[data-controller='permission-picker']") do
      picker = find("input[role=combobox]")
      picker.fill_in with: "Logistics"
      assert_selector "li[role=presentation]", text: "Logistics"
      assert_selector "li[role=option]", text: "Issue equipment"
      assert_no_selector "li[role=option]", text: "Sign in attendees"
      picker.fill_in with: "Sign in attendees"
      picker.send_keys(:enter)
    end
    select "Entire event", from: "Coverage"
    click_button "Assign"
    assert_text "Permissions assigned."
    click_link "Effective access"
    find("input[role=combobox]").fill_in with: "Jordan"
    find("[role=option]", text: /Jordan/).click
    click_button "Check access"
    assert_text "Entire event · Person · Jordan Example"
    click_link "Assignments"
    fill_in "Search assignments", with: "Jordan"
    assert_text "1–1 of 1 assignments"
    find("summary", text: /Jordan Example/).click
    within("turbo-frame#assignments details[open]") do
      picker = find("input[role=combobox]")
      assert_equal "Sign in attendees", picker.value
      picker.fill_in with: "Housing"
      find("li[role=option]", text: "Manage housing and bed assignments").click
      click_button "Update assignment"
    end
    assert_text "Assignment updated."
    fill_in "Search assignments", with: "Jordan"
    assert_text "1–1 of 1 assignments"
    assert_text "Manage housing and bed assignments"
    find("input[name='grant_ids[]']").click
    accept_confirm { click_button "Revoke selected" }
    assert_text "Assignments revoked."
    assert_not event.event_permission_grants.exists?(recipient: "person:#{staff.id}")
    click_link "By person"
    fill_in "Staff member", with: "Jordan"
    find("[role=option]", text: /Jordan/).click
    click_button "Edit permissions"
    find("input[value='event:housing']").click
    find("input[value='tree:issue']").click
    click_button "Save permissions"
    assert_text "Direct permissions saved."
    assert_selector "input[value='event:housing']:checked"
    assert_selector "input[value='tree:issue']:checked"
  end
end
