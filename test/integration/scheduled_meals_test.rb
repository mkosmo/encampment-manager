require "test_helper"

class ScheduledMealsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    travel_to Time.utc(2030, 1, 5, 12, 59)
    @director = Person.create!(local_name: "Director")
    @user = users(:one)
    @user.update!(person: @director)
    sign_in @user
    wing = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    @event = Event.create!(name: "Camp", organization: wing, activity_director: @director, accountability_phase: "active")
    @person = Person.create!(capid: "001234")
    @attendee = @event.attendees.create!(person: @person, name: "Alex Example", assignment: "Student", student: true, cadet: true, status: "present")
    @event.attendees.create!(person: @director, name: "Director", assignment: "Director", student: false, cadet: false, status: "away")
    @fields = { name: "Breakfast", location: "Dining hall", guests: 3,
      meal_date: "2030-01-05", start_time: "07:00", end_time: "07:02" }
    @path = event_scheduled_meals_path(@event)
  end

  test "bulk schedules include both dates, preserve wall times across DST and skip duplicates" do
    fields = @fields.merge(meal_date: "2030-03-09", last_date: "2030-03-11", start_time: "23:30", end_time: "00:15")
    post @path, params: { scheduled_meal: fields, bulk: "1" }
    assert_redirected_to event_meals_path(@event)
    schedules = @event.scheduled_meals.order(:starts_at).to_a
    assert_equal 3, schedules.length
    assert_equal [ 9, 10, 11 ], schedules.map { |s| s.starts_at.in_time_zone(@event.meal_time_zone).day }
    assert_equal [ 5, 4, 4 ], schedules.map { |s| s.starts_at.utc.hour }
    schedules.each do |schedule|
      assert_equal 45.minutes, schedule.ends_at - schedule.starts_at
      assert_equal 3, schedule.guests
      assert_equal @user.id, schedule.versions.first.whodunnit
    end
    post @path, params: { scheduled_meal: fields.merge(last_date: "2030-03-12", guests: 5), bulk: "1" }
    assert_equal 4, @event.scheduled_meals.count
    assert_equal 1, @event.scheduled_meals.where(guests: 5).count
    assert_match(/Skipped 3/, flash[:notice])
    assert_empty @event.meals
  end

  test "invalid ranges and nonexistent local times leave no partial batch" do
    fields = @fields.merge(meal_date: "2030-03-09", last_date: "2030-03-11", start_time: "02:30", end_time: "03:30")
    post @path, params: { bulk: "1", scheduled_meal: fields }
    assert_response :unprocessable_content
    assert_select "input[name='scheduled_meal[last_date]'][value='2030-03-11']"
    assert_empty @event.scheduled_meals
    post @path, params: { bulk: "1", scheduled_meal: fields.merge(last_date: "2030-03-08") }
    assert_response :unprocessable_content
    assert_empty @event.scheduled_meals
  end

  test "managers configure reusable event options and plan in local time" do
    travel_to Time.utc(2030, 1, 5, 11, 59)
    get edit_event_meal_settings_path(@event)
    assert_response :success
    patch event_meal_settings_path(@event), params: { event: { meal_names: " Brunch\nBRUNCH\n Dinner",
      meal_locations: "West\nEast", meal_time_zone: "Eastern Time (US & Canada)" } }
    assert_redirected_to event_meals_path(@event)
    assert_equal %w[Brunch Dinner], @event.reload.meal_names
    get new_event_scheduled_meal_path(@event)
    assert_select "select[name='scheduled_meal[location]'] option[value=West]"
    assert_select "select[name='scheduled_meal[name]'] option[value=Brunch]"
    post @path, params: { scheduled_meal: @fields }
    assert_redirected_to event_meals_path(@event)
    schedule = @event.scheduled_meals.sole
    assert_equal Time.utc(2030, 1, 5, 12), schedule.starts_at
    get edit_event_scheduled_meal_path(@event, schedule)
    assert_select "input[name='scheduled_meal[start_time]'][value='07:00']"
    patch event_scheduled_meal_path(@event, schedule), params: { scheduled_meal: { name: "Brunch" } }
    assert_equal "Brunch", schedule.reload.name
    get event_meals_path(@event)
    assert_select "button", text: "Open now"
    delete event_scheduled_meal_path(@event, schedule)
    assert_empty @event.scheduled_meals
  end

  test "an earlier end time rolls over to the next local day and can be edited back" do
    post @path, params: { scheduled_meal: @fields.merge(meal_date: "2030-01-31", start_time: "23:30", end_time: "00:15") }
    schedule = @event.scheduled_meals.sole
    assert_equal Time.utc(2030, 2, 1, 5, 30), schedule.starts_at
    assert_equal Time.utc(2030, 2, 1, 6, 15), schedule.ends_at
    get edit_event_scheduled_meal_path(@event, schedule)
    assert_select "input[type=date][value='2030-01-31']", count: 1
    assert_select "input[type=time][value='23:30']"
    assert_select "input[type=time][value='00:15']"
    patch event_scheduled_meal_path(@event, schedule), params: { scheduled_meal: @fields }
    assert_equal 2.minutes, schedule.reload.ends_at - schedule.starts_at
  end

  test "automatic transitions snapshot at opening, preserve counts and allow manual reopen" do
    post @path, params: { scheduled_meal: @fields }
    schedule = @event.scheduled_meals.sole
    MealScheduleJob.perform_now
    assert_empty @event.meals
    @attendee.update!(status: "away")
    travel_to schedule.starts_at
    2.times { MealScheduleJob.perform_now }
    meal = @event.meals.reload.sole
    assert_equal 3, meal.expected
    assert_equal "meal-scheduler", meal.versions.first.whodunnit
    post record_event_meal_path(@event, meal), params: { token: SecureRandom.uuid, quantity: 2 }
    travel_to schedule.ends_at
    MealScheduleJob.perform_now
    assert meal.reload.closed_at?
    patch reopen_event_meal_path(@event, meal)
    MealScheduleJob.perform_now
    assert_nil meal.reload.closed_at
    assert_equal 2, meal.entries.counted.sum(:quantity)
  end

  test "manual opening and closure are not repeated by the scheduler" do
    post @path, params: { scheduled_meal: @fields }
    schedule = @event.scheduled_meals.sole
    2.times { post open_event_scheduled_meal_path(@event, schedule) }
    meal = @event.meals.sole
    patch close_event_meal_path(@event, meal)
    travel_to schedule.starts_at
    MealScheduleJob.perform_now
    assert meal.reload.closed_at?
    travel_to schedule.ends_at
    patch reopen_event_meal_path(@event, meal)
    MealScheduleJob.perform_now
    assert_nil meal.reload.closed_at
    assert_equal 1, @event.meals.count
  end

  test "invalid, missed and unauthorized schedules" do
    post @path, params: { scheduled_meal: @fields.merge(end_time: @fields[:start_time]) }
    assert_response :unprocessable_content
    post @path, params: { scheduled_meal: @fields }
    travel_to @event.scheduled_meals.sole.ends_at
    MealScheduleJob.perform_now
    assert_empty @event.meals
    @event.update!(activity_director: @person)
    @event.staff_assignments.create!(person: @director, access_approved: true)
    @event.event_permission_grants.create!(recipient: "staff", capability: "count_meals", coverage: "event")
    post @path, params: { bulk: "1", scheduled_meal: @fields.merge(last_date: "2030-01-08") }
    assert_response :forbidden
    get edit_event_meal_settings_path(@event)
    assert_response :forbidden
    post open_event_scheduled_meal_path(@event, @event.scheduled_meals.sole)
    assert_response :forbidden
    delete event_scheduled_meal_path(@event, @event.scheduled_meals.sole)
    assert_response :forbidden
  end
end
