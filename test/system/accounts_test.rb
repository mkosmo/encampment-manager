require "application_system_test_case"

class AccountsTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "admin dropdown fits a narrow screen and dismisses with Escape or an outside click" do
    actor = users(:one)
    actor.update!(person: Person.create!(local_name: "Operator"), otp_required_for_login: true,
      otp_secret: User.generate_otp_secret)
    actor.person.role_assignments.create!(scope_type: "global", role: "admin")
    sign_in actor
    original_size = page.current_window.size
    page.current_window.resize_to(360, 740)
    visit events_path
    toggle = find("nav summary", text: "Admin")
    toggle.click
    assert_link "Security", href: two_factor_rules_path
    assert page.evaluate_script("document.querySelector('nav details div').getBoundingClientRect().right <= innerWidth")
    find("nav details a", text: "People").send_keys(:escape)
    assert_no_selector "nav details[open]"
    assert_selector "nav summary:focus"
    toggle.click
    find("h1", text: "Events").click
    assert_no_selector "nav details[open]"
  ensure
    page.current_window.resize_to(*original_size) if original_size
  end

  test "search and page event staff and invite the selected matches" do
    actor = users(:one)
    actor.update!(person: Person.create!(local_name: "Operator"), otp_required_for_login: true,
      otp_secret: User.generate_otp_secret)
    actor.person.role_assignments.create!(scope_type: "global", role: "admin")
    sign_in actor
    wing = CAPWATCH::Organization.create!(orgid: "100", name: "Test Wing")
    event = Event.create!(name: "Winter Camp", organization: wing, activity_director: actor.person)
    26.times do |i|
      person = Person.create!(capid: (1000 + i).to_s)
      CAPWATCH::Member.create!(capid: person.capid, orgid: "100", name_first: "Test", name_last: i < 2 ? "Jones" : "Smith")
      CAPWATCH::MemberContact.create!(capid: person.capid, record_type: "EMAIL", priority: "PRIMARY",
        contact: "member#{i}@example.org")
      event.staff_assignments.create!(person: person)
    end
    Person.create!(local_name: "Guest")
    visit events_path
    find("nav summary", text: "Admin").click
    within "nav details" do
      assert_link "People", href: people_path
      assert_link "Manage roles", href: role_assignments_path
      assert_link "Security", href: two_factor_rules_path
      click_link "Accounts"
    end
    select "Winter Camp", from: "Event staff"
    assert_text "of 26"
    click_link "Next"
    assert_text "Page 2"
    fill_in "Search", with: "Jones"
    assert_text "of 2 · Page 1"
    assert_no_text "Smith"
    check "Select page"
    assert_text "2 selected"
    select "Invite", from: "Action"
    accept_confirm { click_button "Apply" }
    assert_text "Invite processed for 2 people"
    assert_equal 2, AccountInvitation.count
  end
end
