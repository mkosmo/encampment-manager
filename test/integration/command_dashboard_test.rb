require "test_helper"

class CommandDashboardTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @director = Person.create!(local_name: "Private Director")
    @user = users(:one)
    @user.update!(person: @director)
    sign_in @user
    wing = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    @event = Event.create!(name: "Camp", organization: wing, activity_director: @director)
    @staff = Person.create!(local_name: "Private Staff", local_rank: "C/Maj")
    @event.staff_assignments.create!(person: @staff, access_approved: true)
    @path = event_command_dashboard_path(@event)
  end

  test "preparation does not imply a zero headcount" do
    get @path
    assert_response :success
    assert_includes response.body, "2 people eligible"
    assert_not_includes response.body, "Total on site"
  end

  test "live headcounts, unconfirmed checks, trips and meal totals are independent" do
    Accountability::Roster.new(@event).freeze!
    @event.attendees.find_by!(person: @staff).update!(status: "present")
    @event.attendees.find_by!(person: @director).update!(status: "away", return_due_at: 5.minutes.ago)
    Accountability::Operations.new(@event, @user).start_check!("Private Check")
    meal = Meal.open_for!(@event, @user, name: "Private Meal", location: "Hall", guests: 2)
    meal.entries.create!(user: @user, request_id: SecureRandom.uuid, quantity: 2)
    meal.entries.create!(user: @user, request_id: SecureRandom.uuid, quantity: 3, voided_at: Time.current)
    get @path
    assert_response :success
    assert_select "a", text: /Cadet cadre\s*1/
    assert_select "a", text: /Overdue trips\s*1/
    assert_select "a", text: /Unconfirmed at check\s*1/
    assert_select "a", text: /Private Meal\s*2 \/ 3/
    get display_event_command_dashboard_path(@event)
    assert_response :success
    assert_select "header, footer, [data-command-target=report] a", count: 0
    assert_not_includes response.body, "Private"
    assert_includes response.headers["Cache-Control"], "no-store"
    @event.attendees.find_by!(person: @director).update!(status: "present", return_due_at: nil)
    get live_event_command_dashboard_path(@event, display: 1)
    assert_select "div", text: /Total on site\s*2/
    assert_not_includes response.body, "Private"
  end

  test "command grant is event wide, revocable and does not grant attendee access" do
    @event.event_permission_grants.destroy_all
    @user.update!(person: @staff)
    get @path
    assert_response :forbidden
    grant = @event.event_permission_grants.build(recipient: "person:#{@staff.id}", capability: "command_dashboard", coverage: "tree")
    assert_not grant.valid?
    grant.update!(coverage: "event")
    Accountability::Roster.new(@event).freeze!
    get @path
    assert_response :success
    assert_select "[data-command-target=report] a", count: 0
    get event_accountability_path(@event)
    assert_response :forbidden
    grant.destroy!
    get live_event_command_dashboard_path(@event)
    assert_response :forbidden
    get display_event_command_dashboard_path(@event)
    assert_response :forbidden
  end
end
