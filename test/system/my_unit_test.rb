require "application_system_test_case"

class MyUnitTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "flight staff can add notes without losing attendance selections" do
    user = users(:one)
    user.update!(person: Person.create!(local_name: "Flight Commander"))
    sign_in user
    unit = CAPWATCH::Organization.create!(orgid: "115", name: "Wing")
    event = Event.create!(name: "Camp", organization: unit, activity_director: Person.create!(local_name: "Director"))
    flight = event.event_organizations.create!(name: "Alpha", student_assignable: true)
    event.staff_assignments.create!(person: user.person, event_organization: flight, access_approved: true)
    member = Person.create!(capid: "00123")
    event.students.create!(person: member, registration_id: "123", registration_status: "Slotted", slotted: true,
      first_name: "Test", last_name: "Cadet", grade: "C/Amn", event_organization: flight,
      registration_data: "{}", registration_digest: "sample")
    Accountability::Roster.new(event).freeze!
    event.update!(accountability_phase: "active")
    attendee = event.attendees.find_by!(person: member)
    attendee.update!(status: "present")
    event.event_permission_grants.create!(recipient: "person:#{user.person_id}", capability: "edit_notes", coverage: "event")
    event.event_permission_grants.create!(recipient: "person:#{user.person_id}", capability: "details", coverage: "unit")
    visit event_path(event)
    click_link "My Flight / My Squadron"
    fill_in "Find a member", with: "00123"
    check "C/Amn Test Cadet"
    assert_text "1 selected"
    find("summary", text: "View or add notes").click
    fill_in "New note", with: "Needs a replacement tag"
    fill_in "Current location", with: "Classroom"
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    event.attendees.find_by!(person: user.person).update!(status: "present")
    broadcast_change(event)
    assert_text "2 signed in on site", wait: 6
    assert_checked_field "C/Amn Test Cadet"
    assert_field "Current location", with: "Classroom"
    assert_field "New note", with: "Needs a replacement tag"
    assert_field "Find a member", with: "00123"
    attendee.update!(location: "Bus stop", last_seen_at: Time.current)
    broadcast_change(event)
    assert_text "Bus stop", wait: 6
    assert_unchecked_field "C/Amn Test Cadet"
    assert_text "Attendance changed"
    check "C/Amn Test Cadet"
    click_button "Add note"
    assert_text "Needs a replacement tag"
    find("summary", text: "Edit note").click
    fill_in "Note text", with: "Replacement issued"
    click_button "Save changes"
    assert_text "Edited by Flight Commander"
    assert_text "Replacement issued"
    assert_checked_field "C/Amn Test Cadet"
    fill_in "Current location", with: "Classroom"
    click_button "Mark present"
    assert_text "Marked 1 present"
    assert_equal "Classroom", attendee.reload.location
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    event.attendees.find_by!(person: user.person).update!(status: "absent")
    broadcast_change(event)
    assert_text "1 member · 1 signed in on site · 1 no-show", wait: 6
    assert_includes all("article[data-unit-roster-target=row]").last.text, "No Show"
    event.staff_assignments.sole.update!(access_approved: false)
    broadcast_change(event)
    assert_text "Access changed", wait: 6
    assert_no_text "Test Cadet"
  end

  private
    def broadcast_change(event)
      Turbo::StreamsChannel.broadcast_update_to(event, :accountability, target: "accountability-signal",
        html: '<span data-accountability-target="signal"></span>')
    end
end
