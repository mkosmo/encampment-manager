require "application_system_test_case"

class AccountsTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "admin can provision by CAPID without sending an invitation" do
    actor = users(:one)
    actor.update!(person: Person.create!(local_name: "Operator"), password: "admin-passphrase",
      otp_required_for_login: true, otp_secret: User.generate_otp_secret)
    actor.person.role_assignments.create!(scope_type: "global", role: "admin")
    sign_in actor
    CAPWATCH::Organization.create!(orgid: "100", name: "Example Wing")
    CAPWATCH::Member.create!(capid: "00456", orgid: "100", name_first: "Casey", name_last: "Example")
    CAPWATCH::MemberContact.create!(capid: "00456", record_type: "EMAIL", priority: "PRIMARY", contact: "casey@example.org")
    visit accounts_path
    find("summary", text: "Invite or provision by CAPID").click
    fill_in "CAPID", with: "00456"
    click_button "Provision account"
    assert_current_path review_account_provisions_path
    assert_selector "h2", text: "Casey Example"
    fill_in "Current password", with: "admin-passphrase"
    fill_in "Current verification code", with: actor.current_otp
    click_button "Create account"
    assert_current_path account_provisions_path
    assert_selector "h1", text: "Account created"
    assert_equal 20, find("#temporary-password").text.length
    click_link "Done"
    assert_current_path accounts_path
    assert_text "Temporary password"
    assert_no_selector "#temporary-password"
    assert_no_link "Provision account"
    assert_empty AccountInvitation.all
  end

  test "admin dropdown fits a narrow screen and dismisses with Escape or an outside click" do
    actor = users(:one)
    actor.update!(person: Person.create!(local_name: "Operator"), otp_required_for_login: true,
      otp_secret: User.generate_otp_secret)
    actor.person.role_assignments.create!(scope_type: "global", role: "admin")
    sign_in actor
    original_size = page.current_window.size
    visit events_path
    assert_no_button "Menu"
    assert_link "Events"
    [ 320, 360, 390, 430, 768 ].each do |width|
      page.current_window.resize_to(width, 740)
      assert_button "Menu"
      assert_no_selector "header nav"
      assert page.evaluate_script("document.querySelector('header').offsetHeight <= 65")
      click_button "Menu"
      assert_selector "header nav"
      assert_button "Sign out"
      assert page.evaluate_script("document.querySelector('header').scrollWidth <= innerWidth")
      find("header summary", text: "Operator").click
      assert_link "Profile"
      click_button "Menu"
    end
    click_button "Menu"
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
    assert_no_selector "header nav"
    click_button "Menu"
    find("header a", text: "Events").send_keys(:escape)
    assert_selector "header button:focus", text: "Menu"
    assert_no_selector "header nav"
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
    assert_equal find_field("Event staff").rect.y, find_field("Search").rect.y
    original_size = page.current_window.size
    begin
      page.current_window.resize_to(360, 740)
      assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")
      assert_operator find_field("Search").rect.y, :>, find_field("Event staff").rect.y
    ensure
      page.current_window.resize_to(*original_size)
    end
    click_link "Next"
    assert_text "Page 2 of 2"
    within "nav[aria-label='Account pages']" do
      select "50", from: "Per page"
      assert_text "1–26 of 26 · Page 1 of 1"
      assert_no_link "Next"
    end
    assert_equal find_field("Event staff").rect.height, find_field("Search").rect.height
    fill_in "Search", with: "absent"
    assert_text "0 results"
    assert_no_button "Apply", disabled: :all
    fill_in "Search", with: "Jones"
    assert_text "of 2 · Page 1"
    assert_no_text "Smith"
    assert_select "Per page", selected: "50"
    check "Select page"
    assert_text "2 selected"
    select "Invite", from: "Action"
    accept_confirm { click_button "Apply" }
    assert_text "Invite processed for 2 people"
    assert_equal 2, AccountInvitation.count
  end
end
