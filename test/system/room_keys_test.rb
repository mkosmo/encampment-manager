require "application_system_test_case"

class RoomKeysBrowserTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "select keys across building searches and verify the complete return" do
    CAPWATCH::Member.create!(capid: "123456", name_first: "Event", name_last: "Director")
    director = Person.create!(capid: "123456")
    user = users(:one)
    user.update!(person: director)
    sign_in user
    unit = CAPWATCH::Organization.create!(orgid: "115", name: "Example Wing")
    event = Event.create!(name: "Test Camp", activity_director: director, organization: unit)
    event.event_permission_grants.create!(recipient: "person:#{director.id}", capability: "equipment_directory", coverage: "event")
    CAPWATCH::Member.create!(capid: "603110", name_first: "Outside", name_last: "Driver")
    room = event.dorm_buildings.create!(name: "691").dorm_rooms.create!(name: "1-101")
    room.dorm_beds.create!(event: event, person: director, number: 1)
    event.dorm_buildings.create!(name: "681").dorm_rooms.create!(name: "1-121")
    visit event_housing_path(event)
    click_link "Room keys"
    fill_in "Total keys for 691/1-101", with: "2"
    fill_in "Total keys for 681/1-121", with: "1"
    click_button "Save inventory"
    assert_text "3 total"
    click_link "Check out"
    fill_in "Find available keys", with: "691"
    find("label", text: "691/1-101 #1").click
    fill_in "Find available keys", with: "681"
    click_button "Select visible"
    assert_text "2 selected"
    scan_capid "123456"
    assert_field "Key holder", with: "Event Director · 123456"
    assert_text "Assigned room · 691/1-101"
    assert_text "Already held by this person · None"
    assert_no_text "Who has keys to this room"
    click_button "Select · 691/1-101 #2"
    assert_text "3 selected"
    click_button "Selected · 691/1-101 #2"
    find_field("Key holder").send_keys(:enter)
    assert_text "2 selected"
    scan_capid "603110"
    assert_text "No matching results."
    check "Include full directory"
    assert_field "Key holder", with: "Outside Driver · 603110"
    scan_capid "603110"
    assert_field "Key holder", with: "Outside Driver · 603110"
    assert_text "No visible room assignment"
    assert_no_text "Assigned room · 691/1-101"
    assert_empty event.room_key_loans
    fill_in "Key holder", with: "Driver"
    find("li[role=option]", text: "Outside Driver").click
    assert_text "2 selected"
    click_button "Check out selected"
    assert_text "2 outstanding"
    scan_capid "123456"
    assert_text "Who has keys to this room"
    assert_text "691/1-101 #1 — Outside Driver · 603110"
    assert_no_text "681/1-121 #1 — Outside Driver"
    check "Include full directory"
    scan_capid "603110"
    assert_text "Already held by this person (2)"
    within "[data-room-keys-target='held']" do
      assert_selector "ul li", count: 2
      assert_selector "li", text: "691/1-101 #1"
      assert_selector "li", text: "681/1-121 #1"
    end
    click_link "Check in (2)"
    find("a[aria-label='Report lost 691/1-101 #1']").click
    assert_field "Key and current custodian", with: "691/1-101 #1 · Outside Driver · 603110"
    accept_confirm { click_button "Mark lost" }
    assert_text "Missing keys (1)"
    click_link "Lost room keys report"
    assert_text "1 missing key"
    assert_text "Custodian · Outside Driver"
    click_link "Lost and found"
    accept_confirm { click_button "Found · Return to holder" }
    assert_text "Missing keys (0)"
    click_link "Check in (2)"
    assert_field "Find outstanding keys"
    scan_capid "999999"
    assert_text "No outstanding keys found for CAPID 999999"
    assert_no_text "Outside Driver"
    scan_capid "603110"
    assert_text "2 outstanding keys for CAPID 603110"
    assert_text "Outside Driver"
    click_button "Select visible"
    assert_text "2 selected"
    find_field("Find outstanding keys").send_keys(:enter)
    assert_text "2 selected"
    click_button "Check in selected"
    assert_text "No keys outstanding"
    assert_text "3 available"
  end

  private
    def scan_capid(code)
      Tempfile.create([ "capid", ".png" ]) do |file|
        file.binmode
        file.write(RQRCode::QRCode.new(code).as_png(module_px_size: 8).to_s)
        file.flush
        click_button "Scan with camera"
        find("dialog[open] input[type=file]", visible: :all).set(file.path)
        assert_no_selector "dialog[open]", wait: 8
      end
    end
end
