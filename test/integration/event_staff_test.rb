require "test_helper"

class EventStaffTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @unit = CAPWATCH::Organization.create!(orgid: "100", name: "Example Wing")
    @director = Person.create!(local_name: "Director")
    @event = Event.create!(name: "Camp", organization: @unit, activity_director: @director)
    @manager = Person.create!(local_name: "Morgan")
    @lead = @event.staff_assignments.create!(person: @manager, title: "Officer in Charge", department: "Administration")
    @staff = Person.create!(local_name: "Alex")
    @report = @event.staff_assignments.create!(person: @staff, manager: @lead)
    CAPWATCH::Member.create!(capid: "012345", name_first: "Casey", name_last: "Member", rank: "Capt")
  end

  test "director is required and roster lookup creates a person without an account" do
    sign_in_as @director
    @director.role_assignments.create!(role: "admin", scope_type: "global")
    details = { name: "New camp", orgid: @unit.orgid }
    [ "", "999999" ].each do |identifier|
      post events_path, params: { event: details.merge(activity_director_identifier: identifier) }
      assert_response :unprocessable_content
    end
    assert_difference "Person.count" do
      assert_no_difference "User.count" do
        post events_path, params: { event: details.merge(activity_director_identifier: "012345") }
      end
    end
    event = Event.find_by!(name: "New camp")
    assert_equal "012345", event.activity_director.capid
    get event_path(event)
    assert_select "#staff p", text: "Capt Casey Member"
    get edit_event_path(event)
    assert_select "form p", text: "Capt Casey Member"
    get new_event_staff_assignment_path(event)
    assert_select "option", text: "Activity director · Capt Casey Member"
  end

  test "director can add multiple positions for one CAPID and change reporting lines" do
    sign_in_as @director
    get event_path(@event)
    assert_select "a", text: "Add staff"
    get edit_event_path(@event)
    assert_response :forbidden
    get new_event_staff_assignment_path(@event, manager_id: @lead.id)
    assert_select "option[selected][value=?]", @lead.id

    assert_difference "Person.count", 1 do
      assert_difference "StaffAssignment.count", 2 do
        [ @lead.id, "" ].each do |manager_id|
          post event_staff_assignments_path(@event), params: {
            staff_assignment: { identifier: "012345", manager_id: manager_id, title: "  ", department: "" }
          }
          assert_redirected_to event_path(@event, anchor: "staff")
        end
      end
    end
    member = Person.find_by!(capid: "012345")
    assert_nil member.user
    assert_equal 2, member.staff_assignments.count
    position = member.staff_assignments.find_by!(manager: @lead)
    assert_nil position.title
    assert_equal users(:one).id, position.versions.last.whodunnit
    patch event_staff_assignment_path(@event, position), params: { staff_assignment: { manager_id: @report.id } }
    assert_equal @report, position.reload.manager
    get event_path(@event)
    assert_select "#staff [data-tree-target='chart'] > ol > li > details:not([open]) > summary", text: /1 direct report/
    assert_select "#staff details details:not([open]) li", text: /Capt Casey Member.*Administration/m
    assert_select "#staff details[open]", count: 0
    assert_select "#staff", text: /Reports to/, count: 0
  end

  test "blank departments inherit dynamically until overridden" do
    child = @event.staff_assignments.create!(person: @director, manager: @report, department: "  ")
    assert_equal "Administration", child.effective_department
    @lead.update!(department: "Operations")
    assert_equal "Operations", child.reload.effective_department
    @report.update!(department: "Training")
    assert_equal "Training", child.reload.effective_department
    assert_nil child.title
  end

  test "event admin cannot create loops, link another event or orphan reports" do
    admin = Person.create!(local_name: "Admin")
    admin.role_assignments.create!(role: "admin", scope_type: "event", event: @event)
    sign_in_as admin
    other = Event.create!(name: "Other", organization: @unit, activity_director: @director)
    outside = other.staff_assignments.create!(person: @staff)
    path = event_staff_assignment_path(@event, @lead)
    get edit_event_staff_assignment_path(@event, @lead)
    assert_response :success
    assert_select "option[value=?]", @report.id, count: 0
    [ @lead, @report, outside ].each do |invalid|
      patch path, params: { staff_assignment: { manager_id: invalid.id } }
      assert_response :unprocessable_content
      assert_nil @lead.reload.manager_id
    end
    assert_no_difference "StaffAssignment.count" do
      delete path
      assert_redirected_to event_path(@event, anchor: "staff")
    end
  end

  test "a manager can only manage direct reports of their supervising position" do
    sign_in_as @manager
    other = @event.staff_assignments.create!(person: @manager, title: "Instructor")
    child = @event.staff_assignments.create!(person: @director, manager: @report)
    get event_path(@event)
    assert_response :success
    assert_select "a", text: "Add direct report", count: 1
    get edit_event_staff_assignment_path(@event, @report)
    assert_select "option", count: 1
    patch event_staff_assignment_path(@event, @report), params: { staff_assignment: { title: "Assistant" } }
    assert_equal "Assistant", @report.reload.title
    [ "", @report.id, other.id ].each do |manager_id|
      patch event_staff_assignment_path(@event, @report), params: { staff_assignment: { manager_id: manager_id } }
      assert_response :forbidden
    end
    patch event_staff_assignment_path(@event, child), params: { staff_assignment: { manager_id: @lead.id } }
    assert_response :forbidden
    delete event_staff_assignment_path(@event, child)
    assert_response :forbidden
    post event_staff_assignments_path(@event), params: { staff_assignment: { manager_id: @lead.id, identifier: "012345" } }
    assert_response :see_other
    added = @event.staff_assignments.find_by!(person: Person.find_by!(capid: "012345"))
    assert_difference "StaffAssignment.count", -1 do
      delete event_staff_assignment_path(@event, added)
    end
  end

  test "ordinary staff can operate accountability without managing positions or the student roster" do
    sign_in_as @staff
    get event_path(@event)
    assert_response :success
    assert_select "nav[aria-label='Event actions'] details", count: 0
    assert_select "a", text: "Accountability"
    assert_select "a", text: "Student roster", count: 0
    @staff.role_assignments.create!(role: "viewer", scope_type: "event", event: @event)
    get event_path(@event)
    assert_response :success
    assert_select "a", text: "Add staff", count: 0
    post event_staff_assignments_path(@event), params: { staff_assignment: { identifier: "012345", manager_id: @report.id } }
    assert_response :forbidden
    assert_nil Person.find_by(capid: "012345")
  end

  test "staff chart and directory link only accessible attendees in this event" do
    sign_in_as @director
    @staff.update!(capid: "012345")
    other = Event.create!(name: "Other", organization: @unit, activity_director: @director)
    attributes = { name: "Snapshot", assignment: "Staff", student: false, cadet: false, status: "expected" }
    other.attendees.create!(**attributes, person: @manager)
    director = @event.attendees.create!(**attributes, person: @director)
    staff = @event.attendees.create!(**attributes, person: @staff)
    paths = [ event_path(@event), event_reports_staff_directory_path(@event) ]
    paths.each do |path|
      get path
      assert_response :success
      assert_select "a[href=?]", event_attendee_path(@event, director), text: "Director"
      assert_select "a[href=?]", event_attendee_path(@event, staff), text: @staff.staff_name
      assert_select "a", text: "Morgan", count: 0
    end

    viewer = Person.create!(local_name: "Viewer")
    viewer.role_assignments.create!(role: "viewer", scope_type: "event", event: @event)
    sign_in_as viewer
    paths.each do |path|
      get path
      assert_response :success
      assert_select "a[href=?]", event_attendee_path(@event, staff), count: 0
      assert_select "a[href=?]", event_attendee_path(@event, director), count: 0
    end
  end

  private
    def sign_in_as(person)
      users(:one).update!(person: person, otp_required_for_login: true, otp_secret: User.generate_otp_secret)
      sign_in users(:one)
    end
end
