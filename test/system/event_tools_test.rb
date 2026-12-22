require "application_system_test_case"

class EventToolsTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "event shortcuts fit desktop and phone screens" do
    director = Person.create!(local_name: "Director")
    actor = users(:one)
    actor.update!(person: director)
    sign_in actor
    wing = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    event = Event.create!(name: "Camp", organization: wing, activity_director: director,
      registration_zone_url: "https://example.org/register")
    visit event_path(event)
    tools = find("nav[aria-label='Event tools']")
    assert_selector "nav[aria-label='Event tools'] a", count: 9
    assert_equal 3, tools.evaluate_script("getComputedStyle(this).gridTemplateColumns.split(' ').length")
    page.current_window.resize_to(390, 844)
    assert_equal 2, tools.evaluate_script("getComputedStyle(this).gridTemplateColumns.split(' ').length")
    assert tools.evaluate_script("this.scrollWidth <= this.clientWidth")
    assert tools.evaluate_script("this.firstElementChild.offsetWidth === this.clientWidth")
    assert_link "Registration Zone", href: event.registration_zone_url
  ensure
    page.current_window.resize_to(1400, 1400)
  end
end
