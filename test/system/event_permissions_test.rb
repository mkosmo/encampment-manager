require "application_system_test_case"

class EventPermissionsBrowserTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "assign an individual permission, confirm its source and revoke it" do
    user = users(:one)
    user.update!(person: Person.create!(local_name: "Director"))
    sign_in user
    wing = CAPWATCH::Organization.create!(orgid: "10", name: "Test Wing")
    event = Event.create!(name: "Winter", organization: wing, activity_director: user.person)
    staff = Person.create!(local_name: "Jordan Example")
    event.staff_assignments.create!(person: staff)
    visit event_path(event)
    click_link "Permissions"
    find("summary", text: "Assign permissions").click
    fill_in "Find recipients", with: "person jordan"
    assert_no_selector "input[name='recipients[]'][value=staff]"
    find("label", text: /Person · Jordan Example/).click
    assert_text "1 selected"
    select "Sign in attendees", from: "Permission or set"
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
    find("input[name='grant_ids[]']").click
    accept_confirm { click_button "Revoke selected" }
    assert_text "Assignments revoked."
    assert_not event.event_permission_grants.exists?(recipient: "person:#{staff.id}")
  end
end
