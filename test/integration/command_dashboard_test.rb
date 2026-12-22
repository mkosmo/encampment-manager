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

  test "shared command counts refresh after an attendee changes" do
    cache = ActiveSupport::Cache::MemoryStore.new
    Accountability::Roster.new(@event).freeze!
    assert_equal 0, CommandDashboard.new(@event, cache: cache).counts["present"]
    assert_equal 0, CommandDashboard.new(@event, cache: cache).counts["present"]
    @event.attendees.first.update!(status: "present")
    assert_equal 1, CommandDashboard.new(@event, cache: cache).counts["present"]
  end

  test "roster updates reach the event and ancestors but skip sibling flights" do
    squadron = @event.event_organizations.create!(name: "Squadron")
    flight = @event.event_organizations.create!(name: "Alpha", parent: squadron)
    sibling = @event.event_organizations.create!(name: "Bravo", parent: squadron)
    @event.staff_assignments.sole.update!(event_organization: flight)
    Accountability::Roster.new(@event).freeze!
    streams = []
    collect = ->(notification) { streams << notification.payload[:broadcasting] }
    ActiveSupport::Notifications.subscribed(collect, "broadcast.action_cable") do
      Accountability::Updates.broadcast(@event, attendees: @event.attendees)
    end
    prefix = @event.to_gid_param
    assert_includes streams, "#{prefix}:accountability"
    assert_includes streams, "#{prefix}:unit_updates:#{flight.id}"
    assert_includes streams, "#{prefix}:unit_updates:#{squadron.id}"
    assert_not_includes streams, "#{prefix}:unit_updates:#{sibling.id}"
    assert_equal 3, streams.size
  end

  test "live accountability returns only changed rows and keeps aggregate totals" do
    Accountability::Roster.new(@event).freeze!
    path = live_event_accountability_path(@event)
    get path
    versions = css_select("[data-live-row]").map { |row| row["data-live-row"] }
    assert_equal 2, versions.size
    @event.attendees.find_by!(person: @staff).update!(status: "present", location: "Dining hall")
    get path, headers: { "X-Background-Poll" => "1", "X-Roster-Versions" => versions.join(",") }
    assert_select "[data-live-row]", count: 1, text: /Dining hall/
    assert_select "template[data-keep-row]", count: 1
    assert_not_empty css_select("#attendee-list")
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
