require "test_helper"

class MealsTest < ActionDispatch::IntegrationTest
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
    @fields = { meal: { name: "Dinner", location: "Mess hall", guests: 2 } }
    post event_meals_path(@event), params: @fields
    @meal = @event.meals.sole
    @path = record_event_meal_path(@event, @meal)
  end

  test "scheduled and closed meals page independently while open meals stay visible" do
    7.times do |i|
      start = (i + 1).days.from_now
      @event.scheduled_meals.create!(name: "Upcoming #{i}", location: "Hall", user: @user, starts_at: start, ends_at: start + 1.hour)
      @event.meals.create!(name: "Past #{i}", location: "Hall", user: @user, on_site: 0, closed_at: i.days.ago)
    end
    get event_meals_path(@event)
    assert_select "#open a", text: /Dinner/
    assert_select "#scheduled strong", count: 5
    assert_select "#closed > a", count: 5
    assert_select "#closed > a", text: /Past 0/
    get css_select("#scheduled nav a").first["href"]
    assert_select "#scheduled strong", count: 2
    assert_select "#scheduled strong", text: /Upcoming 6/
    assert_select "#closed > a", count: 5
    get css_select("#closed nav a").first["href"]
    assert_select "#open a", text: /Dinner/
    assert_select "#scheduled strong", count: 2
    assert_select "#closed > a", count: 2
    assert_select "#closed > a", text: /Past 6/
    get event_meals_path(@event, closed_page: 999, scheduled_page: -1)
    assert_select "#closed > a", count: 2
    assert_select "#scheduled strong", count: 5
  end

  test "opening freezes on-site counts and scans update location once per meal" do
    assert_equal 3, @meal.expected
    get event_meals_path(@event)
    assert_response :success
    get event_meal_path(@event, @meal)
    assert_select "input[name=scan_code]"
    assert_select "button", text: "+1 person"
    post @path, params: { scan_code: "001234", token: SecureRandom.uuid }, as: :json
    assert_response :success
    assert_equal "Mess hall", @attendee.reload.location
    assert_equal @user.id, @attendee.movements.sole.user_id
    get event_attendee_path(@event, @attendee)
    assert_select "ol li", text: /Update location · Mess hall.*Meal · Dinner/m
    post @path, params: { scan_code: "001234", token: SecureRandom.uuid }, as: :json
    assert_response :unprocessable_content
    assert_equal 1, @attendee.movements.count
    @attendee.update!(status: "away")
    assert_equal 3, @meal.reload.expected
    post event_meals_path(@event), params: @fields
    other = @event.meals.where.not(id: @meal.id).sole
    assert_equal 2, other.expected
    post record_event_meal_path(@event, other), params: { scan_code: "001234", token: SecureRandom.uuid }, as: :json
    assert_response :unprocessable_content
    assert_empty other.entries
  end

  test "manual groups are retry safe, auditable and reversible until closing" do
    token = SecureRandom.uuid
    2.times { post @path, params: { quantity: 4, token: token }, as: :json }
    entry = @meal.entries.sole
    assert_equal @user.id, entry.versions.last.whodunnit
    assert_empty @attendee.movements
    get live_event_meal_path(@event, @meal)
    assert_select "dd", text: "4", count: 2
    get event_reports_meal_headcounts_path(@event)
    assert_response :success
    assert_select "td", text: "+1"
    patch undo_event_meal_path(@event, @meal), params: { entry_id: entry.id }
    assert entry.reload.voided_at?
    post @path, params: { quantity: 0, token: SecureRandom.uuid }, as: :json
    assert_response :unprocessable_content
    patch close_event_meal_path(@event, @meal)
    post @path, params: { quantity: 1, token: SecureRandom.uuid }, as: :json
    assert_response :unprocessable_content
    assert_empty @meal.entries.counted
    get event_meal_path(@event, @meal)
    assert_select "input[name=scan_code]", count: 0
  end

  test "delegated managers can resume counting without resetting headcounts or scans" do
    @event.update!(activity_director: @person)
    @event.staff_assignments.create!(person: @director, access_approved: true)
    @event.event_permission_grants.create!(recipient: "person:#{@director.id}", capability: "manage_meals", coverage: "event")
    post @path, params: { scan_code: "001234", token: SecureRandom.uuid }, as: :json
    post @path, params: { quantity: 2, token: SecureRandom.uuid }, as: :json
    patch close_event_meal_path(@event, @meal)
    assert @meal.reload.closed_at?
    get event_meal_path(@event, @meal)
    assert_select "button", text: "Reopen meal"
    @event.attendees.find_by!(person: @director).update!(status: "present")
    patch reopen_event_meal_path(@event, @meal)
    assert_redirected_to event_meal_path(@event, @meal)
    assert_nil @meal.reload.closed_at
    assert_equal @user.id, @meal.versions.last.whodunnit
    assert_equal 3, @meal.expected
    post @path, params: { scan_code: "001234", token: SecureRandom.uuid }, as: :json
    assert_response :unprocessable_content
    post @path, params: { quantity: 1, token: SecureRandom.uuid }, as: :json
    assert_equal 4, @meal.entries.counted.sum(:quantity)
    assert_equal 1, @attendee.movements.count
  end

  test "second entrance shares totals but cannot repeat a scan or undo another counter" do
    post @path, params: { scan_code: "001234", token: SecureRandom.uuid }, as: :json
    post @path, params: { quantity: 2, token: SecureRandom.uuid }, as: :json
    entry = @meal.entries.find_by!(attendee_id: nil)
    other = users(:two)
    counter = Person.create!(local_name: "Second counter")
    other.update!(person: counter)
    @event.staff_assignments.create!(person: counter, access_approved: true)
    @event.event_permission_grants.create!(recipient: "staff", capability: "count_meals", coverage: "event")
    sign_in other
    post @path, params: { scan_code: "001234", token: SecureRandom.uuid }, as: :json
    assert_response :unprocessable_content
    patch undo_event_meal_path(@event, @meal), params: { entry_id: entry.id }
    assert_nil entry.reload.voided_at
    post @path, params: { quantity: 1, token: SecureRandom.uuid }, as: :json
    get live_event_meal_path(@event, @meal)
    assert_select "dd", text: "4"
    assert_equal 1, @attendee.movements.count
  end

  test "counting does not grant general accountability, management or report access" do
    @event.update!(activity_director: @person)
    @event.staff_assignments.create!(person: @director, access_approved: true)
    @event.event_permission_grants.destroy_all
    get event_meal_path(@event, @meal)
    assert_response :forbidden
    @event.event_permission_grants.create!(recipient: "staff", capability: "count_meals", coverage: "event")
    get event_accountability_path(@event)
    assert_response :forbidden
    get event_reports_meal_headcounts_path(@event)
    assert_response :forbidden
    patch close_event_meal_path(@event, @meal)
    assert_response :forbidden
    post @path, params: { scan_code: "001234", token: SecureRandom.uuid }, as: :json
    assert_response :success
    post event_meals_path(@event), params: @fields
    assert_response :forbidden
    @meal.update!(closed_at: Time.current)
    get event_meal_path(@event, @meal)
    assert_select "button", text: "Reopen meal", count: 0
    patch reopen_event_meal_path(@event, @meal)
    assert_response :forbidden
    assert @meal.reload.closed_at?
    other = Event.create!(organization: @event.organization, name: "Other", activity_director: @director)
    get event_meal_path(other, @meal)
    assert_response :not_found
  end
end
