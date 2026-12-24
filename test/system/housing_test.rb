require "application_system_test_case"

class HousingSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "set up a dorm and find an occupant on a phone" do
    director = Person.create!(local_name: "Camp Director")
    user = users(:one)
    user.update!(person: director)
    sign_in user
    unit = CAPWATCH::Organization.create!(orgid: "115", name: "Example Wing")
    event = Event.create!(name: "Test Camp", activity_director: director, organization: unit)
    page.current_window.resize_to(390, 844)
    visit event_path(event)
    within("nav[aria-label='Event tools']") { click_link "Housing" }
    find("summary", text: "No bed needed (0)").click
    fill_in "Staff member or student", with: "Director"
    find("li[role=option]", text: "Camp Director").click
    click_button "Mark no bed needed"
    assert_text "0 unassigned"
    find("summary", text: "No bed needed (1)").click
    click_button "Restore to bed list"
    assert_text "1 unassigned"
    fill_in "Building name", with: "North"
    click_button "Add building"
    fill_in "Room number or name", with: "103"
    fill_in "Suite (optional)", with: "A"
    select "Spare", from: "Room status"
    click_button "Add room"
    assert_text "Suite A · Room 103"
    fill_in "Unassigned staff or student", with: "Director"
    find("li[role=option]", text: "Camp Director").click
    fill_in "Open bed", with: "103"
    find("li[role=option]", text: "Bed 2").click
    click_button "Assign bed"
    assert_text "1 occupied"
    find("summary", text: "North").click
    assert_no_text "Suite A · Room 103"
    event.dorm_buildings.create!(name: "South")
    refresh
    assert_text "South"
    assert_no_text "Suite A · Room 103"
    fill_in "Find a room or occupant", with: "Director"
    assert_no_text "South"
    assert_text "Suite A · Room 103"
    fill_in "Find a room or occupant", with: ""
    assert_text "South"
    assert_no_text "Suite A · Room 103"
    find("summary", text: "North").click
    fill_in "Find a room or occupant", with: "Director"
    assert_text "1 shown"
    assert_text "Camp Director"
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
    accept_confirm { click_button "Release" }
    assert_text "0 occupied"
  ensure
    page.current_window.resize_to(1400, 1400)
  end
end
