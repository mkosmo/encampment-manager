require "application_system_test_case"

class UnitFiltersTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "filtering narrows duplicate names and submits the selected charter's ORGID" do
    user = users(:one)
    user.update!(person: Person.create!(local_name: "Staff"), otp_required_for_login: true,
      otp_secret: User.generate_otp_secret)
    user.person.role_assignments.create!(scope_type: "global", role: "admin")
    recipient = Person.create!(local_name: "Recipient")

    CAPWATCH::Organization.create!(name: "Western HQ", region: "WST", wing: "WST", unit: "001", scope: "REGION", orgid: "1")
    CAPWATCH::Organization.create!(name: "West HQ", region: "WST", wing: "WA", unit: "001", scope: "WING", orgid: "2")
    group = CAPWATCH::Organization.create!(name: "Group 4", region: "WST", wing: "WA", unit: "004", scope: "GROUP", orgid: "3")
    CAPWATCH::Organization.create!(name: "Group 4", region: "WST", wing: "OR", unit: "004", scope: "GROUP", orgid: "4")
    CAPWATCH::Organization.create!(name: "Flying Sqdn", region: "WST", wing: "WA", unit: "045", scope: "UNIT",
      orgid: "5", next_level: 3)

    sign_in user
    visit role_assignments_path
    fill_in "CAPID or Person UUID", with: recipient.id
    choose "Region"
    assert_no_selector "select[data-unit-filter-target=parent]", visible: true
    choose "Wing"
    select "Western HQ (WST-WST-001)", from: "Region"
    choose "Squadron"
    select "West HQ (WST-WA-001)", from: "Wing"
    fill_in "Scope", with: "wa045"
    find("li[role=option]", text: "Flying Sqdn").click
    choose "Group"
    assert_field "Scope", with: ""
    fill_in "Scope", with: "group 4"
    assert_selector "li[role=option]", count: 1
    find("li[role=option]", text: "Group 4 (WST-WA-004)").click
    click_button "Assign role"
    assert_text "Role assigned."
    assert_equal group.orgid, recipient.role_assignments.sole.orgid
  end
end
