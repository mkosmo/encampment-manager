require "application_system_test_case"

class CommandDashboardSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "event accountability updates an affected attendee and preserves the other row" do
    director = Person.create!(local_name: "Director Example")
    user = users(:one)
    user.update!(person: director)
    sign_in user
    wing = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    event = Event.create!(name: "Camp", organization: wing, activity_director: director)
    staff = Person.create!(local_name: "Staff Example")
    event.staff_assignments.create!(person: staff)
    Accountability::Roster.new(event).freeze!
    visit event_accountability_path(event)
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    assert_selector "[data-attendee]", count: 2
    stable = event.attendees.find_by!(person: director)
    page.execute_script("window.stableRow = document.getElementById('live_#{stable.id}')")
    attendee = event.attendees.find_by!(person: staff)
    attendee.update!(status: "present", location: "Dining hall")
    Accountability::Updates.broadcast(event, attendees: [ attendee ])
    assert_selector "[data-attendee]", text: "Dining hall", wait: 6
    assert page.evaluate_script("window.stableRow === document.getElementById('live_#{stable.id}')")
  end

  test "command post refreshes aggregate counts without leaving display mode" do
    director = Person.create!(local_name: "Director Example")
    user = users(:one)
    user.update!(person: director)
    sign_in user
    wing = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    event = Event.create!(name: "Camp", organization: wing, activity_director: director)
    Accountability::Roster.new(event).freeze!
    visit event_path(event)
    click_link "Command dashboard"
    click_link "Command post display"
    assert_selector "h1", text: "Command post"
    assert_no_text "Director Example"
    assert_selector "[data-command-target=report]", text: /Total on site\s*0/
    event.attendees.sole.update!(status: "present")
    page.execute_script("document.getElementById('accountability-signal').append(document.createElement('span'))")
    assert_selector "[data-command-target=report]", text: /Total on site\s*1/, wait: 6
    assert_no_text "Director Example"
    click_link "Exit display"
    assert_selector "h1", text: "Command dashboard"
  end
end
