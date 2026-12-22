require "application_system_test_case"

class NotesSummaryTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "filter, jump pages, reveal and open a note" do
    person = Person.create!(local_name: "Camp Director")
    actor = users(:one)
    actor.update!(person: person)
    sign_in actor
    wing = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    event = Event.create!(name: "Camp", organization: wing, activity_director: person)
    26.times do |i|
      event.member_notes.create!(person: person, author: actor, classification: "general", note_text: "Message #{i}")
    end
    event.member_notes.create!(person: person, author: actor, classification: "privileged", note_text: "Restricted detail")
    visit event_reports_notes_path(event)
    assert_text "1–25 of 27"
    select "2", from: "jump"
    assert_text "26–27 of 27"
    fill_in "Note content", with: "Message 23"
    assert_text "1–1 of 1"
    assert_text "Message 23"
    assert_current_path event_reports_notes_path(event)
    fill_in "Note content", with: ""
    assert_text "Privileged note redacted"
    click_button "Show privileged notes"
    assert_text "Restricted detail"
    within("article", text: "Restricted detail") { click_link "Camp Director" }
    assert_selector "h1", text: "Member notes"
  end
end
