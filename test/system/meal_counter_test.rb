require "application_system_test_case"

class MealCounterTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  setup do
    @director = Person.create!(local_name: "Director")
    @user = users(:one)
    @user.update!(person: @director)
    sign_in @user
    wing = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    @event = Event.create!(name: "Camp", organization: wing, activity_director: @director, accountability_phase: "active")
    @person = Person.create!(capid: "001234")
    @attendee = @event.attendees.create!(person: @person, name: "Alex Example", assignment: "Student", student: true, cadet: true, status: "present")
    @event.attendees.create!(person: @director, name: "Director", assignment: "Director", student: false, cadet: false, status: "away")
  end

  test "jump directly to a scheduled or closed meal page" do
    11.times do |i|
      start = (i + 1).days.from_now
      @event.scheduled_meals.create!(name: "Upcoming #{i}", location: "Hall", user: @user, starts_at: start, ends_at: start + 1.hour)
      @event.meals.create!(name: "Past #{i}", location: "Hall", user: @user, on_site: 0, closed_at: i.days.ago)
    end
    visit event_meals_path(@event)
    within "#scheduled" do
      assert_button "Previous", disabled: true
      select "3", from: "Scheduled meals page"
    end
    assert_text "Upcoming 10"
    within "#closed" do
      select "2", from: "Closed meals page"
    end
    assert_text "Past 5"
    assert_button "Next", disabled: true
    assert_text "Upcoming 10"
  end

  test "bulk schedule one meal per day" do
    visit event_meals_path(@event)
    click_link "Bulk schedule meals"
    assert_selector "h1", text: "Bulk schedule meals"
    select "Lunch", from: "Meal"
    fill_in "Location", with: "Dining hall"
    fill_in "First date", with: Date.tomorrow
    fill_in "Last date", with: Date.tomorrow + 2
    fill_in "Start time", with: Time.current.change(hour: 12, min: 0)
    fill_in "End time", with: Time.current.change(hour: 13, min: 0)
    click_button "Create meals"
    assert_text "Scheduled 3 meals"
    assert_text "Lunch · Dining hall", count: 3
  end

  test "saved choices work on both forms and allow one-off values" do
    @event.update!(meal_names: %w[Brunch Supper], meal_locations: %w[East West])
    visit event_meals_path(@event)
    select "Brunch", from: "Meal"
    select "East", from: "Location"
    click_button "Open meal"
    assert_text "Brunch"
    assert_text "East"
    visit new_event_scheduled_meal_path(@event)
    select "Supper", from: "Meal"
    select "Custom…", from: "Location"
    fill_in "Custom location", with: "Annex"
    fill_in "Meal date", with: Date.tomorrow
    fill_in "Start time", with: Time.current.change(hour: 23, min: 30)
    fill_in "End time", with: Time.current.change(hour: 0, min: 15)
    click_button "Save schedule"
    assert_text "Supper · Annex"
    click_link "Edit", exact: true
    assert_field "Custom location", with: "Annex"
    select "West", from: "Location", exact: true
    click_button "Save schedule"
    assert_text "Supper · West"
    schedule = @event.scheduled_meals.sole
    assert_equal 45.minutes, schedule.ends_at - schedule.starts_at
    assert_equal %w[East West], @event.reload.meal_locations
  end

  test "count at the door without navigating between entries" do
    page.current_window.resize_to(375, 812)
    visit event_meals_path(@event)
    select "Dinner", from: "Meal"
    fill_in "Location", with: "Mess hall"
    click_button "Open meal"
    assert_button "+1 person"
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
    fill_in "Scan or enter CAPID", with: "001234"
    click_button "Count", exact: true
    assert_text "Counted Alex Example"
    assert_field "Scan or enter CAPID", with: ""
    3.times { click_button "+1 person" }
    assert_text "3 over target"
    fill_in "Group size", with: "5"
    click_button "Add group"
    assert_text "8 over target"
    click_button "Undo my last manual count (+5)"
    assert_text "3 over target"
    assert_equal 4, @event.meals.sole.entries.counted.sum(:quantity)
    accept_confirm { click_button "Close meal" }
    click_link "Dinner", match: :first
    accept_confirm { click_button "Reopen meal" }
    assert_button "+1 person"
    assert_text "3 over target"
  ensure
    page.current_window.resize_to(1400, 1400)
  end
end
