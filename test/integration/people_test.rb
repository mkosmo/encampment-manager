require "test_helper"

class PeopleTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @actor = Person.create!(local_name: "Director")
    @user = users(:one)
    @user.update!(person: @actor, otp_secret: User.generate_otp_secret, otp_required_for_login: true)
    sign_in @user
    unit = CAPWATCH::Organization.create!(orgid: "101", name: "Example Squadron")
    @event = Event.create!(name: "Camp", organization: unit, activity_director: @actor)
    @details = { capid: "001234", local_name: "Morgan Lee", local_rank: "Capt", local_unit: "Visiting wing" }
  end

  test "director adds a visiting member and continues to the correct reporting line" do
    manager = @event.staff_assignments.create!(person: Person.create!(local_name: "Lead"))
    context = { event_id: @event.id, manager_id: manager.id }
    get new_person_path(context)
    assert_response :success
    assert_no_difference [ "User.count", "RoleAssignment.count", "CAPWATCH::Member.count" ] do
      post people_path(context), params: { person: @details }
    end
    visitor = Person.find_by!(capid: "001234")
    assert_equal @user.id, visitor.versions.last.whodunnit
    assert_equal @user, visitor.local_created_by
    assert_redirected_to new_event_staff_assignment_path(@event, person_id: visitor.id, manager_id: manager.id)
    follow_redirect!
    assert_select "input[name='staff_assignment[identifier]'][value='001234']"
    assert_select "option[selected][value=?]", manager.id
    post event_staff_assignments_path(@event), params: {
      staff_assignment: { identifier: visitor.capid, manager_id: manager.id, title: "Chaplain" }
    }
    assert_equal visitor, manager.direct_reports.sole.person
    assert_equal "Capt Morgan Lee", visitor.display_name
    member = CAPWATCH::Member.create!(capid: visitor.capid, name_first: "Morgan", name_last: "Smith", rank: "Maj")
    assert_equal "Maj Morgan Smith", visitor.reload.display_name
    assert_equal visitor, Person.for_staff(visitor.capid)
    patch person_path(visitor), params: { person: { local_name: "Changed" } }
    assert_response :forbidden
    member.destroy!
    assert_equal "Capt Morgan Lee", visitor.reload.display_name
    assert_not visitor.on_roster?
    users(:two).update!(person: visitor)
    assert_not users(:two).active_for_authentication?
  end

  test "event admins can add and edit guests without changing identity" do
    @event.update!(activity_director: Person.create!(local_name: "Other"))
    @actor.role_assignments.create!(role: "admin", scope_type: "event", event: @event)
    post people_path, params: { person: { local_name: "Guest Speaker", capid: "" } }
    guest = Person.find_by!(local_name: "Guest Speaker")
    get people_path
    assert_select "li", text: /Guest Speaker/
    assert_equal guest, Person.for_staff(guest.id)
    get edit_person_path(guest)
    assert_response :success
    patch person_path(guest), params: { person: { local_name: "Updated Guest", capid: "12345" } }
    assert_nil guest.reload.capid
    assert_equal "Updated Guest", guest.staff_name
    assert_nil guest.user
  end

  test "reuses an unnamed registration identity and prevents duplicate or roster changes" do
    person = Person.create!(capid: @details[:capid])
    assert_nil Person.for_staff(person.capid)
    assert_no_difference "Person.count" do
      post people_path, params: { person: @details }
      assert_response :see_other
      assert_equal "Morgan Lee", person.reload.local_name
      post people_path, params: { person: @details.merge(local_name: "Duplicate") }
      assert_response :unprocessable_content
      CAPWATCH::Member.create!(capid: "009")
      post people_path, params: { person: @details.merge(capid: "009") }
      assert_response :unprocessable_content
      post people_path, params: { person: { capid: "008" } }
      assert_response :unprocessable_content
    end
  end

  test "viewers cannot create people and directors cannot browse unrelated profiles" do
    other = Person.create!(local_name: "Unrelated Guest")
    get people_path
    assert_not_includes response.body, other.local_name
    patch person_path(other), params: { person: @details }
    assert_response :forbidden
    @event.update!(activity_director: other)
    @actor.role_assignments.create!(role: "viewer", scope_type: "event", event: @event)
    get people_path
    assert_response :forbidden
    post people_path, params: { person: @details }
    assert_response :forbidden
    @actor.role_assignments.create!(role: "admin", scope_type: "global")
    get people_path
    assert_response :success
    assert_includes response.body, other.local_name
  end
end
