require "application_system_test_case"

class TrainingScheduleSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "global admin can remove and add lesson rows and change the graduation minimum" do
    person = Person.create!(local_name: "Administrator")
    actor = users(:one)
    actor.update!(person: person, otp_secret: User.generate_otp_secret, otp_required_for_login: true)
    person.role_assignments.create!(scope_type: "global", role: "admin")
    sign_in actor
    visit new_training_edition_path
    assert_selector "tbody tr", count: 71
    assert_field "training_edition_graduation_hours", with: "34"
    assert_button "Use 80% (34 hours)"
    fill_in "Total", with: "2700"
    click_button "Use 80% (36 hours)"
    assert_field "training_edition_graduation_hours", with: "36"
    fill_in "New edition name", with: "Updated curriculum"
    within("tbody tr:first-child") { click_button "Remove" }
    assert_selector "tbody tr", count: 70
    all("button", text: "Add row").last.click
    assert_selector "tbody tr", count: 71
    within("tbody tr:last-child") do
      find("input[name$='[code]']").set("L99")
      find("input[name$='[category]']").set("Leadership")
      find("input[name$='[title]']").set("Test lesson")
    end
    click_button "Save new edition"
    assert_text "Edition saved."
    edition = TrainingEdition.find_by!(name: "Updated curriculum")
    assert_equal 36, edition.graduation_hours
    assert_equal "Test lesson", edition.catalog.fetch("L99")["title"]
    assert_not edition.catalog.key?("L1A")
    assert_equal 34, TrainingEdition.baseline.graduation_hours
  end

  test "director sets up a draft and publishes with acknowledged gaps" do
    person = Person.create!(local_name: "Director")
    actor = users(:one)
    actor.update!(person: person)
    sign_in actor
    unit = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    event = Event.create!(name: "Camp", organization: unit, activity_director: person)
    visit event_path(event)
    click_link "Training schedule"
    accept_confirm { click_button "Start draft" }
    click_link "Add session"
    %w[L8A L8D L3].each do |key|
      find("summary", text: "Add activity code").click
      fill_in "Search activity codes", with: key
      find("details button", text: "#{key} ·").click
    end
    find("button[aria-label='Remove L3']").click
    find("#training_session_start_time").set(Time.zone.local(2026, 12, 27, 8))
    find("#training_session_end_time").set(Time.zone.local(2026, 12, 27, 9))
    click_button "Save session"
    assert_selector "article", text: "60 planned contact min"
    assert_selector "article", text: "L8A / L8D"
    check "acknowledge"
    accept_confirm { click_button "Publish schedule" }
    assert_text "Training schedule published."
    assert_no_link "Edit"
  end
end
