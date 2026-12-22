require "application_system_test_case"

class StaffDirectorySystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "search on a narrow screen and edit a local staff contact" do
    director = Person.create!(local_name: "Director")
    actor = users(:one)
    actor.update!(person: director)
    sign_in actor
    wing = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    event = Event.create!(name: "Camp", organization: wing, activity_director: director)
    guest = Person.create!(local_name: "Sam Guest")
    event.staff_assignments.create!(person: guest, department: "Logistics")
    page.current_window.resize_to(390, 844)
    visit event_path(event)
    click_link "Reports"
    assert_selector "h1", text: "Reports"
    click_link "Staff directory"
    assert_selector "h1", text: "Staff directory"
    fill_in "directory-search", with: "guest log"
    assert_text "1 shown"
    assert_no_selector "tbody", text: "Activity director"
    assert_equal true, page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
    page.execute_script("window.print = () => document.body.dataset.printed = 'yes'")
    click_button "Print directory"
    assert_selector "body[data-printed=yes]"
    click_link "Edit contact"
    fill_in "Cell phone override", with: "5555559876"
    fill_in "Email override", with: "guest@example.org"
    click_button "Save contact"
    assert_link "guest@example.org"
    fill_in "directory-search", with: "5555559876"
    assert_text "1 shown"
    assert_link "(555) 555-9876"
  ensure
    page.current_window.resize_to(1400, 1400)
  end
end
