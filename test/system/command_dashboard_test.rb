require "application_system_test_case"

class CommandDashboardSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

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
