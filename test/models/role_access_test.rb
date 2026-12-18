require "test_helper"

class RoleAccessTest < ActiveSupport::TestCase
  setup do
    @director = Person.create!(local_name: "Director")
    @user = users(:one)
    @person = Person.create!(local_name: "Member")
    @user.update!(person: @person)
    @region = CAPWATCH::Organization.create!(orgid: "1", next_level: 1)
    @wing = CAPWATCH::Organization.create!(orgid: "2", next_level: 1)
    @group = CAPWATCH::Organization.create!(orgid: "3", next_level: 2)
    @unit = CAPWATCH::Organization.create!(orgid: "4", next_level: 3)
    @other = CAPWATCH::Organization.create!(orgid: "5", next_level: 1)
    @camp = Event.create!(activity_director: @director, name: "Camp", organization: @unit)
    @other_camp = Event.create!(activity_director: @director, name: "Other", organization: @other)
  end

  test "region includes wing, group and unit with self-referencing headquarters" do
    grant("viewer", "organization", organization: @region)
    assert_equal 5, Pundit.policy_scope!(@user, CAPWATCH::Organization).count
    assert_equal 2, Pundit.policy_scope!(@user, Event).count
    assert_not EventPolicy.new(@user, @camp).update?
    assert_not RoleAssignmentPolicy.new(@user, RoleAssignment).index?
  end

  test "wing admins inherit down the current hierarchy only" do
    grant("admin", "organization", organization: @wing)
    assert_equal %w[2 3 4], Pundit.policy_scope!(@user, CAPWATCH::Organization).order(:orgid).pluck(:orgid)
    assert_equal @camp, Pundit.policy_scope!(@user, Event).sole
    assert EventPolicy.new(@user, @camp).update?
    assert_not EventPolicy.new(@user, @other_camp).show?
    @group.update!(next_level: 5)
    assert_not EventPolicy.new(@user, @camp).show?
    @wing.delete
    assert_empty Pundit.policy_scope!(@user, CAPWATCH::Organization)
  end

  test "event roles do not give access to the host or its other events" do
    other = Event.create!(activity_director: @director, name: "Next year", organization: @unit)
    grant("admin", "event", event: @camp)
    assert EventPolicy.new(@user, @camp).update?
    assert_not EventPolicy.new(@user, other).show?
    assert_not EventPolicy.new(@user, @camp).create?
    assert_empty Pundit.policy_scope!(@user, CAPWATCH::Organization)
    assert_not Pundit.policy!(@user, @unit).show?
  end

  test "overlapping grants are additive and revocation removes only the scoped role" do
    grant("viewer", "global")
    admin = grant("admin", "event", event: @camp)
    assert_equal 2, Pundit.policy_scope!(@user, Event).count
    assert EventPolicy.new(@user, @camp).update?
    assert_not EventPolicy.new(@user, @other_camp).update?
    admin.destroy!
    assert_not EventPolicy.new(@user, @camp).update?
    assert EventPolicy.new(@user, @camp).show?
  end

  test "CAPWATCH absence overrides a global admin grant without deleting it" do
    @person.update!(capid: "001")
    grant("admin", "global")
    assert_empty Pundit.policy_scope!(@user, Event)
    assert_not RoleAccess.new(@user).global_admin?
    CAPWATCH::Member.create!(capid: "001")
    assert RoleAccess.new(@user).global_admin?
    assert_equal 2, Pundit.policy_scope!(@user, Event).count
  end

  test "duplicate grants and ambiguous targets are rejected" do
    grant("admin", "global")
    assert_raises(ActiveRecord::RecordInvalid) { grant("admin", "global") }
    assert_raises(ActiveRecord::RecordInvalid) { grant("admin", "event") }
    assert_raises(ActiveRecord::RecordInvalid) { grant("viewer", "organization", organization: @unit, event: @camp) }
    assert_raises(ActiveRecord::RecordInvalid) { grant("unknown", "global") }
  end

  private
    def grant(role, scope_type, **target)
      @person.role_assignments.create!(role: role, scope_type: scope_type, **target)
    end
end
