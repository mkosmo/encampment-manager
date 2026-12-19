require "test_helper"

class RoleAssignmentsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @director = Person.create!(local_name: "Director")
    @actor = Person.create!(local_name: "Admin")
    @recipient = Person.create!(local_name: "Recipient")
    @wing = CAPWATCH::Organization.create!(name: "Home wing", orgid: "10", next_level: 10)
    @unit = CAPWATCH::Organization.create!(name: "Squadron", orgid: "11", next_level: 10)
    @other = CAPWATCH::Organization.create!(name: "Other wing", orgid: "20", next_level: 20)
    @event = Event.create!(activity_director: @director, name: "Training", organization: @unit)
    @other_event = Event.create!(activity_director: @director, name: "Restricted", organization: @other)
    users(:one).update!(person: @actor, otp_required_for_login: true, otp_secret: User.generate_otp_secret)
    sign_in users(:one)
  end

  test "unit labels include charters while submitted values remain scoped IDs" do
    @wing.update!(name: "TEXAS WING HQ", region: "SWR", wing: "TX", unit: "001", scope: "WING")
    @unit.update!(region: "SWR", wing: "TX", unit: "451", scope: "UNIT")
    @actor.role_assignments.create!(role: "admin", scope_type: "organization", organization: @wing)
    get role_assignments_path
    assert_equal %w[organization:11 organization:10], css_select("option[value^='organization:']").map { |option| option["value"] }
    assert_select "option[value='organization:10']", text: "Texas Wing HQ (SWR-TX-001)"
    assert_select "option[value='organization:11'][data-region=SWR][data-wing=TX][data-level=UNIT]", text: "Squadron (SWR-TX-451)"
    assert_select "option[value='organization:20']", count: 0
    assert_select "li", text: /Admin · Texas Wing HQ \(SWR-TX-001\)/
    assert_not_includes response.body, "Organization ·"
    get events_path
    assert_select "li span", text: "Squadron (SWR-TX-451)"
    assert_not_includes response.body, "Your units"
    assert_select "a[href=?]", new_event_path, text: "New event"
    assert_select "form[action=?]", events_path, count: 0
    get new_event_path
    assert_response :success
    assert_select "select[name='event[orgid]'] option[value='11']", text: "Squadron (SWR-TX-451)"
    assert_select "select[name='event[orgid]'] option[value='20']", count: 0
    assert_select "a[href=?]", events_path, text: "Cancel"
  end

  test "unassigned users see no data and cannot grant roles" do
    get root_path
    assert_response :success
    assert_not_includes response.body, @event.name
    get role_assignments_path
    assert_response :forbidden
    assign("global")
    assert_response :forbidden
  end

  test "wing viewers see subordinate events but cannot delegate or create events" do
    @actor.role_assignments.create!(role: "viewer", scope_type: "organization", organization: @wing)
    get root_path
    assert_response :success
    assert_includes response.body, @event.name
    assert_not_includes response.body, @other_event.name
    assert_select "a[href=?]", new_event_path, count: 0
    get new_event_path
    assert_response :forbidden
    assign("event:#{@event.id}")
    assert_response :forbidden
    post events_path, params: { event: { name: "Invalid", orgid: @unit.orgid } }
    assert_response :forbidden
  end

  test "event admins may delegate only within their event" do
    @actor.role_assignments.create!(role: "admin", scope_type: "event", event: @event)
    sibling = Event.create!(activity_director: @director, name: "Sibling", organization: @unit)
    assign("event:#{sibling.id}")
    assert_response :forbidden
    assign("organization:#{@unit.orgid}")
    assert_response :forbidden
    assign("event:#{@event.id}")
    assert_redirected_to role_assignments_path
    assert_equal @event, @recipient.role_assignments.sole.event
  end

  test "wing admins can assign and revoke subordinate roles with an audit trail" do
    @actor.role_assignments.create!(role: "admin", scope_type: "organization", organization: @wing)
    get role_assignments_path
    assert_response :success
    assert_includes response.body, @unit.name
    assert_not_includes response.body, @other_event.name
    assign("event:#{@event.id}")
    assert_redirected_to role_assignments_path
    assignment = @recipient.role_assignments.sole
    assert_equal users(:one).id, assignment.versions.sole.whodunnit
    delete role_assignment_path(assignment)
    assert_redirected_to role_assignments_path
    assert_empty @recipient.role_assignments.reload
  end

  test "forged form submissions cannot expand authority" do
    @actor.role_assignments.create!(role: "admin", scope_type: "organization", organization: @wing)
    assert_no_difference "RoleAssignment.count" do
      [ "global", "organization:20", "event:#{@other_event.id}", "organization:" ].each do |target|
        assign(target)
        assert_response :forbidden
      end
    end
    post events_path, params: { event: { name: "Invalid", orgid: "20" } }
    assert_response :forbidden
    assert_difference "Event.count" do
      post events_path, params: { event: { name: "Valid", orgid: "11", activity_director_identifier: @director.id } }
    end
  end

  test "global admins can delegate global authority but cannot revoke their own global admin role" do
    own = @actor.role_assignments.create!(role: "admin", scope_type: "global")
    assign("global")
    assert_equal "global", @recipient.role_assignments.sole.scope_type
    delete role_assignment_path(own)
    assert_response :forbidden
    assert RoleAssignment.exists?(own.id)
  end

  private
    def assign(target)
      post role_assignments_path, params: { role_assignment: { identifier: @recipient.id, target: target, role: "admin" } }
    end
end
