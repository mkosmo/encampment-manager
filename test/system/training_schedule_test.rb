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

  test "viewer follows a flight's published program and opens details without editing" do
    travel_to Time.utc(2026, 12, 27, 15)
    viewer = Person.create!(local_name: "Viewer")
    actor = users(:one)
    actor.update!(person: viewer)
    org = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    event = Event.create!(name: "Winter Encampment", organization: org, activity_director: Person.create!(local_name: "Director"),
      training_edition: TrainingEdition.baseline, published_training_mode: "organization", training_published_at: Time.current,
      start_date: Date.new(2026, 12, 27), end_date: Date.new(2026, 12, 29))
    viewer.role_assignments.create!(role: "viewer", scope_type: "event", event: event)
    sign_in actor
    parent = event.event_organizations.create!(name: "Squadron")
    alpha, bravo = %w[Alpha Bravo].map { |name| event.event_organizations.create!(name: name, parent: parent, student_assignable: true) }
    Time.use_zone(event.meal_time_zone) do
      [
        [ nil, "X9", "Breakfast", "07:00", "08:00" ],
        [ parent, "L2C", "Daily drill practice", "08:15", "09:00" ],
        [ alpha, "A8", "Cyber domain", "09:00", "10:00" ],
        [ bravo, "F3", "Fitness", "09:00", "10:00" ],
        [ nil, "X12", "Lights out", "21:30", "06:00" ]
      ].each do |unit, code, title, first, last|
        row = event.training_sessions.build(published: true, code: code, title: title, event_organization: unit,
          location: "Building 3", uniform: "OCP", instructor: "Training team")
        row.set_times("2026-12-27", first, last)
        row.save!
      end
    end
    visit event_training_schedule_path(event)
    click_link "Calendar"
    assert_selector ".planner-block", count: 5
    assert_no_selector ".planner-block i"
    assert_no_link "Add session"
    assert_no_button "Undo"
    find("select[aria-label='Calendar audience']").select("Squadron › Alpha")
    assert_selector ".planner-lane", count: 1
    assert_selector ".planner-block", count: 4
    assert_no_selector ".planner-block", text: "Fitness"
    assert_selector ".planner-block", text: "Daily drill practice"
    page.current_window.resize_to(390, 844)
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
    find(".planner-block", text: "Cyber domain").click
    within "dialog[open]" do
      assert_text "Building 3"
      assert_text "OCP"
      assert_text "Training team"
      assert_no_button "Save session"
      click_button "Close"
    end
    find("button[aria-label='Next period']").click
    assert_selector ".planner-block[data-continuation]", text: "Lights out"
    find("button[aria-label='Next period']").click
    assert_text "No published sessions for this selection."
    find("button[aria-label='Previous period']").click
    find("select[aria-label='Calendar view']").select("7 days")
    assert_selector ".planner-lane", count: 7
    click_link "List view"
    assert_selector "article", text: "Cyber domain"
    assert_no_selector "article", text: "Fitness"
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  test "editor can cancel, revert one day and revert the visible seven days" do
    director = Person.create!(local_name: "Director")
    actor = users(:one)
    actor.update!(person: director)
    org = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    event = Event.create!(name: "Camp", organization: org, activity_director: director,
      training_edition: TrainingEdition.baseline, training_mode: "all", published_training_mode: "all",
      training_published_at: Time.current, start_date: Date.new(2026, 12, 27), end_date: Date.new(2027, 1, 4))
    sign_in actor
    Time.use_zone(event.meal_time_zone) do
      [ 0, 6, 7 ].each do |offset|
        row = event.training_sessions.build(code: "L3", title: "Draft #{offset}")
        row.set_times((event.start_date + offset).iso8601, "08:00", "09:00")
        row.save!
      end
      row = event.training_sessions.build(code: "L3", title: "Original", published: true)
      row.set_times(event.start_date.iso8601, "08:00", "09:00")
      row.save!
    end
    visit event_training_schedule_path(event, draft: 1)
    find("select[aria-label='Calendar view']").select("Day")
    assert_selector ".planner-lane", count: 1
    dismiss_confirm(/2026-12-27/) { click_button "Revert to published" }
    assert_text "Revert canceled"
    assert_selector ".planner-block", text: "Draft 0"
    accept_confirm(/2026-12-27/) { click_button "Revert to published" }
    assert_selector ".planner-block", text: "Original"
    assert_button "Undo", disabled: true
    find("select[aria-label='Calendar view']").select("7 days")
    assert_selector ".planner-block", text: "Draft 6"
    accept_confirm(/2026-12-27 through 2027-01-02/) { click_button "Revert to published" }
    assert_text "Draft reverted to published for 2026-12-27 through 2027-01-02"
    assert_selector ".planner-lane", count: 7
    assert_no_selector ".planner-block", text: "Draft 6"
    assert_equal [ "Draft 7", "Original" ], event.training_sessions.where(published: false).order(:title).pluck(:title)
    click_button "Revert to published"
    assert_text "already matches"
    click_link "View published"
    assert_selector ".planner-published"
    assert_no_button "Revert to published"
  end

  test "calendar moves, resizes and undoes draft changes without leaving the day" do
    person = Person.create!(local_name: "Director")
    actor = users(:one)
    actor.update!(person: person)
    sign_in actor
    org = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    event = Event.create!(name: "Camp", organization: org, activity_director: person,
      training_edition: TrainingEdition.baseline, training_mode: "organization",
      start_date: Date.new(2026, 12, 27), end_date: Date.new(2026, 12, 29))
    flight = event.event_organizations.create!(name: "Alpha", student_assignable: true)
    visit event_training_schedule_path(event)
    assert_selector ".planner-lane", count: 2
    find("button[data-code='L3']").click
    hour = find(".planner-axis div", text: "08:00")
    page.driver.browser.action.move_to(hour.native).move_by(120, -55).click.perform
    assert_selector ".planner-block", text: "L3"
    block = find(".planner-block")
    assert_equal "08:00", event.training_sessions.sole.starts_at.in_time_zone(event.meal_time_zone).strftime("%H:%M")
    width = page.evaluate_script("document.querySelector('.planner-lane').offsetWidth")
    page.driver.browser.action.drag_and_drop_by(block.native, width, 60).perform
    assert_selector ".planner-lane[data-index='1'] .planner-block"
    row = event.training_sessions.sole
    assert_equal flight.id, row.event_organization_id
    initial = row.duration
    page.driver.browser.action.drag_and_drop_by(find(".planner-block i").native, 0, 30).perform
    assert_text "Draft saved"
    assert_equal initial + 15, row.reload.duration
    click_button "Undo"
    assert_text "Change undone"
    assert_equal initial, row.reload.duration
    find(".planner-block").click
    fill_in "Session title", with: "Flight leadership"
    click_button "Save session"
    assert_selector ".planner-block", text: "Flight leadership"
    find("select[aria-label='Calendar view']").select("7 days")
    assert_selector ".planner-lane", count: 7
    assert_selector ".planner-block", text: "Flight leadership"
    find(".planner-block").click
    fill_in "Contact minutes per student", with: "90"
    click_button "Save session"
    assert_selector "dialog [role=alert]", text: /cannot exceed/
    assert_nil row.reload.credit_minutes
    fill_in "Contact minutes per student", with: ""
    click_button "Duplicate"
    fill_in "Session title", with: "Second session"
    click_button "Save session"
    assert_selector ".planner-block.conflict", count: 2
    find(".planner-block", text: "Second session").click
    accept_confirm { click_button "Remove" }
    assert_selector ".planner-block", count: 1
    assert_no_selector ".planner-block.conflict"
    click_button "Undo"
    assert_selector ".planner-block.conflict", count: 2
  end

  test "calendar shows simultaneous flight sessions and overnight blocks on desktop and mobile" do
    person = Person.create!(local_name: "Director")
    actor = users(:one)
    actor.update!(person: person)
    sign_in actor
    org = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    event = Event.create!(name: "Winter Encampment", organization: org, activity_director: person,
      training_edition: TrainingEdition.baseline, training_mode: "organization",
      start_date: Date.new(2026, 12, 27), end_date: Date.new(2026, 12, 29))
    flights = %w[Alpha Bravo Charlie].map { |name| event.event_organizations.create!(name: name, student_assignable: true) }
    Time.use_zone(event.meal_time_zone) do
      add = lambda do |code, start, finish, unit = nil|
        row = event.training_sessions.build(code: code, title: event.training_edition.catalog.fetch(code)["title"], event_organization: unit)
        row.set_times("2026-12-27", start, finish)
        row.save!
      end
      add.call("L2A", "06:45", "07:00")
      add.call("X9", "07:00", "08:00")
      add.call("X12", "21:00", "06:00")
      add.call("X13", "22:00", "06:00")
      add.call("X10", "11:45", "12:45")
      flights.each_with_index do |flight, i|
        first, second, third = %w[L2C A8 F3].rotate(i)
        add.call(first, "08:15", "09:00", flight)
        add.call(second, "09:15", "10:00", flight)
        add.call(third, "10:15", "11:00", flight)
      end
    end
    visit event_training_schedule_path(event)
    assert_selector ".planner-block", count: 14
    assert_no_selector ".planner-block.conflict"
    find("button[aria-label='Next period']").click
    assert_selector ".planner-block[data-continuation]", count: 2
    find("button[aria-label='Previous period']").click
    page.current_window.resize_to(390, 844)
    visit event_training_schedule_path(event)
    assert_selector ".planner-lane", count: 4
    assert_no_selector ".planner aside"
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
    find(".planner-block", text: "X9").click
    assert_selector "dialog[open]"
    assert_field "Start", with: "07:00"
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  test "director sets up a draft and publishes with acknowledged gaps" do
    person = Person.create!(local_name: "Director")
    actor = users(:one)
    actor.update!(person: person)
    sign_in actor
    unit = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    event = Event.create!(name: "Camp", organization: unit, activity_director: person)
    visit event_path(event)
    click_link "Schedule"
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
    assert_text "Draft saved"
    click_link "List, review & publish"
    assert_selector "article", text: "60 planned contact min"
    assert_selector "article", text: "L8A / L8D"
    check "acknowledge"
    accept_confirm { click_button "Publish schedule" }
    assert_text "Training schedule published."
    assert_no_link "Edit"
  end
end
