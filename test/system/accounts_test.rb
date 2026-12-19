require "application_system_test_case"

class AccountsTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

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
    visit accounts_path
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
