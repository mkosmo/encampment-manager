require "application_system_test_case"

class StaffSearchTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "staff edits stay on the chart and preserve search and expanded branches" do
    director = Person.create!(local_name: "Jamie Chen")
    user = users(:one)
    user.update!(person: director)
    sign_in user
    unit = CAPWATCH::Organization.create!(orgid: "100", name: "Example Wing")
    event = Event.create!(name: "Camp", organization: unit, activity_director: director)
    lead = event.staff_assignments.create!(person: Person.create!(local_name: "Morgan Lee"))
    report = event.staff_assignments.create!(person: Person.create!(local_name: "Casey Parker"), manager: lead)
    CAPWATCH::Member.create!(capid: "012345", name_first: "Taylor", name_last: "Smith")

    visit event_path(event)
    page.execute_script("document.querySelector('#staff').dataset.visit = 'original'")
    find("#staff summary", match: :first).click
    fill_in "Search staff", with: "Parker"
    within("#staff_assignment_#{report.id}") { click_link "Edit" }
    within "dialog[open]" do
      assert_selector "#staff-editor-title:focus"
      assert_no_selector "[role='listbox']"
      fill_in "Title (optional)", with: "Assistant"
      click_button "Save position"
    end
    assert_no_selector "dialog[open]"
    assert_field "Search staff", with: "Parker"
    assert_text "Assistant"
    assert_current_path event_path(event)
    assert_selector "#staff[data-visit='original']"
    within("#staff_assignment_#{report.id}") { click_link "Edit" }
    within "dialog[open]" do
      assert_field "Title (optional)", with: "Assistant"
      click_button "Cancel"
    end
    assert_no_selector "dialog[open]"
    within("#staff_assignment_#{report.id}") { click_link "Edit" }
    within "dialog[open]" do
      fill_in "Title (optional)", with: "Instructor"
      click_button "Save position"
    end
    assert_text "Instructor"
    click_button "Clear"
    assert_text "Casey Parker"
    within("#staff_assignment_#{report.id}") { click_link "Add direct report" }
    within "dialog[open]" do
      fill_in "Staff member", with: "999999"
      click_button "Save position"
      assert_selector "[role=alert]"
      fill_in "Staff member", with: "012345"
      click_button "Save position"
    end
    assert_text "Taylor Smith"
    within("#staff_assignment_#{report.id} li") { click_link "Edit" }
    within("dialog[open]") { accept_confirm { click_button "Remove position" } }
    assert_no_selector "dialog[open]"
    assert_no_text "Taylor Smith"
    assert_text "Casey Parker"
  end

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
