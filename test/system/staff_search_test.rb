require "application_system_test_case"

class StaffSearchTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "live search reveals matching branches and restores the previous expansion" do
    director = Person.create!(local_name: "Jamie Chen")
    user = users(:one)
    user.update!(person: director)
    sign_in user
    unit = CAPWATCH::Organization.create!(orgid: "100", name: "Example Wing")
    event = Event.create!(name: "Camp", organization: unit, activity_director: director)
    lead = event.staff_assignments.create!(person: Person.create!(local_name: "Morgan Lee"), department: "Logistics")
    manager = event.staff_assignments.create!(person: Person.create!(local_name: "Casey Parker"), manager: lead)
    event.staff_assignments.create!(person: Person.create!(local_name: "Taylor Smith"), manager: manager, title: "Assistant")
    event.staff_assignments.create!(person: Person.create!(local_name: "Jordan Davis"))

    visit event_path(event)
    within "#staff" do
      find("summary", match: :first).click
      assert_text "Casey Parker"
      assert_no_text "Taylor Smith"
      fill_in "Search staff", with: "LOGISTICS smith assistant"
      assert_text "1 match"
      assert_text "Taylor Smith"
      assert_text "Casey Parker"
      assert_no_text "Jordan Davis"
      fill_in "Search staff", with: "unknown"
      assert_text "No matching staff."
      click_button "Clear"
      assert_text "Jordan Davis"
      assert_text "Casey Parker"
      assert_no_text "Taylor Smith"
    end
  end

  test "search for a manager and then move the report back to the director" do
    director = Person.create!(local_name: "Jamie Chen")
    user = users(:one)
    user.update!(person: director, otp_required_for_login: true, otp_secret: User.generate_otp_secret)
    sign_in user
    unit = CAPWATCH::Organization.create!(orgid: "100", name: "Example Wing")
    event = Event.create!(name: "Camp", organization: unit, activity_director: director)
    lead = event.staff_assignments.create!(person: Person.create!(local_name: "Morgan Lee"),
      title: "Officer in Charge", department: "Administration")
    report = event.staff_assignments.create!(person: Person.create!(local_name: "Casey Parker"))

    visit edit_event_staff_assignment_path(event, report)
    assert_field "Reports to", with: "Activity director · Jamie Chen"
    fill_in "Reports to", with: "admin"
    find("li[role=option]", text: "Morgan Lee").click
    click_button "Save position"
    assert_text "Staff position saved."
    assert_equal lead, report.reload.manager

    visit edit_event_staff_assignment_path(event, report)
    assert_field "Reports to", with: "Morgan Lee · Officer in Charge · Administration"
    fill_in "Reports to", with: "chen"
    find("li[role=option]", text: "Activity director").click
    click_button "Save position"
    assert_text "Staff position saved."
    assert_nil report.reload.manager_id
  end
end
