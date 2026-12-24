require "application_system_test_case"

class HousingSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "change and reorder dorm roster columns for the session" do
    director = Person.create!(local_name: "Director")
    user = users(:one)
    user.update!(person: director)
    sign_in user
    unit = CAPWATCH::Organization.create!(orgid: "115", name: "Example Wing")
    event = Event.create!(name: "Test Camp", activity_director: director, organization: unit)
    event.dorm_buildings.create!(name: "North").dorm_rooms.new.configure!({ name: "101" }, 1)
    visit event_reports_dormitory_rosters_path(event)
    find("summary", text: "Roster columns").click
    uncheck "Suite"
    check "Attendee type"
    handle = find("button[aria-label='Move Attendee type']")
    destination = find("button[aria-label='Move Assignment']")
    page.driver.browser.action.click_and_hold(handle.native).move_to(destination.native).release.perform
    assert_selector "li:nth-child(7) #column_type"
    handle.send_keys(:arrow_up)
    assert_selector "li:nth-child(6) #column_type"
    handle.send_keys(:arrow_down)
    assert_selector "li:nth-child(7) #column_type"
    click_button "Preview"
    assert_selector "th[scope=col]:nth-child(6)", text: "Attendee type"
    visit event_reports_dormitory_rosters_path(event)
    assert_selector "th[scope=col]:nth-child(6)", text: "Attendee type"
    assert_no_selector "th[scope=col]", text: "Suite"
  end

  test "open beds filter shows only empty available and spare beds and follows room edits" do
    director = Person.create!(local_name: "Camp Director")
    user = users(:one)
    user.update!(person: director)
    sign_in user
    unit = CAPWATCH::Organization.create!(orgid: "115", name: "Example Wing")
    event = Event.create!(name: "Test Camp", activity_director: director, organization: unit)
    north = event.dorm_buildings.create!(name: "North")
    south = event.dorm_buildings.create!(name: "South")
    room = north.dorm_rooms.new
    room.configure!({ name: "101" }, 2)
    room.dorm_beds.first.update!(person: director)
    north.dorm_rooms.new.configure!({ name: "102", status: "spare" }, 2)
    %w[unavailable maintenance special_use].each do |status|
      south.dorm_rooms.new.configure!({ name: status, status: status }, 2)
    end
    visit event_housing_path(event, include_unavailable: 1)
    check "Open and spare beds only"
    assert_text "3 beds shown"
    assert_no_text "South"
    within "#dorm_room_#{room.id}" do
      assert_no_text "Bed 1"
      assert_text "Bed 2"
    end
    fill_in "Find a room or occupant", with: "102"
    assert_text "2 beds shown"
    assert_no_text "Room 101"
    find("summary", text: "Edit room").click
    select "Maintenance", from: "Room status"
    click_button "Save room"
    assert_text "0 beds shown"
    assert_no_text "Room 102"
    uncheck "Open and spare beds only"
    assert_text "Room 102"
    assert_text "Maintenance"
  end

  test "room edits keep the filtered building and scroll position and show errors inline" do
    director = Person.create!(local_name: "Camp Director")
    user = users(:one)
    user.update!(person: director)
    sign_in user
    unit = CAPWATCH::Organization.create!(orgid: "115", name: "Example Wing")
    event = Event.create!(name: "Test Camp", activity_director: director, organization: unit)
    building = event.dorm_buildings.create!(name: "North")
    rooms = (101..112).map do |number|
      room = building.dorm_rooms.new
      room.configure!({ name: number.to_s, suite: "A" }, 2)
      room
    end
    rooms.first.update!(privileged: true)
    event.dorm_buildings.create!(name: "South")
    visit event_housing_path(event)
    fill_in "Find a room or occupant", with: "112"
    fill_in "Find a room or occupant", with: "North"
    within "#dorm_room_#{rooms.first.id}" do
      find("summary", text: "Edit room").click
      assert_field "Privileged room", checked: true
    end
    within "#dorm_room_#{rooms[7].id}" do
      find("summary", text: "Edit room").click
      select "Maintenance", from: "Room status"
      fill_in "Room number or name", with: "101"
      click_button "Save room"
      assert_selector "[role=alert]", text: /taken/
      assert_field "Room number or name", with: "101"
      fill_in "Room number or name", with: "108"
      page.scroll_to(find_button("Save room"), align: :center)
      position = page.evaluate_script("window.scrollY")
      assert_operator position, :>, 500
      click_button "Save room"
      assert_text "Room saved."
      assert_field "Room status", with: "maintenance"
      assert_in_delta position, page.evaluate_script("window.scrollY"), 40
    end
    assert_field "Find a room or occupant", with: "North"
    assert_text "22 open"
    assert_no_selector "#bed_id option", text: /Room 108/, visible: :all
    fill_in "Find a room or occupant", with: "Maintenance"
    assert_text "1 shown"
    assert_text "Room 108"
  end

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
