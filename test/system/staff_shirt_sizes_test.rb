require "application_system_test_case"

class StaffShirtSizesTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "save a staff size without losing the search" do
    director = Person.create!(local_name: "Director")
    user = users(:one)
    user.update!(person: director)
    sign_in user
    unit = CAPWATCH::Organization.create!(orgid: "115", name: "Example Wing")
    event = Event.create!(name: "Test Camp", activity_director: director, organization: unit)
    lead = Person.create!(local_name: "Team Lead", capid: "01234")
    event.staff_assignments.create!(person: lead, title: "Instructor")

    visit event_path(event)
    find("summary", text: "Manage event").click
    click_link "Staff T-shirt sizes"
    fill_in "Search by name or CAPID", with: "01234"
    assert_text "1 shown"
    select "XL", from: "size_person_#{lead.id}"
    click_button "Save"
    assert_text "Saved"
    assert_field "Search by name or CAPID", with: "01234"
    assert_selector "select#size_person_#{lead.id} option:checked", text: "XL"
    assert_equal "XL", event.staff_shirt_sizes.sole.size
  end
end
