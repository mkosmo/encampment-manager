require "application_system_test_case"

class MemberNotesBrowserTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "director adds and reclassifies a note from the staff chart" do
    user = users(:one)
    user.update!(person: Person.create!(local_name: "Director"))
    sign_in user
    wing = CAPWATCH::Organization.create!(orgid: "18", name: "Test Wing")
    event = Event.create!(name: "Winter", organization: wing, activity_director: user.person)
    staff = Person.create!(local_name: "Staff Member")
    event.staff_assignments.create!(person: staff)
    visit event_path(event)
    click_link "Notes", href: event_member_notes_path(event, staff)
    assert_select "Classification", selected: "General"
    select "Privileged", from: "Classification"
    fill_in "New note", with: "Follow up with the director"
    click_button "Add note"
    assert_text "Privileged note redacted"
    assert_no_text "Follow up with the director"
    fill_in "New note", with: "Unsaved draft"
    click_button "Show privileged notes"
    assert_text "Follow up with the director"
    assert_field "New note", with: "Unsaved draft"
    find("summary", text: "Change classification").click
    select "General", from: "New classification"
    accept_confirm { click_button "Save classification" }
    assert_selector "h2", text: "General"
    assert_equal "general", event.member_notes.sole.classification
  end
end
