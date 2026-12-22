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

  test "count at the door without navigating between entries" do
    page.current_window.resize_to(375, 812)
    visit event_meals_path(@event)
    fill_in "Meal", with: "Dinner"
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
