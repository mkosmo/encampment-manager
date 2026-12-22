class AccountPolicy < ApplicationPolicy
  def index?
    access.administrator?
  end

  def manage?
    Scope.new(user, Person.all).resolve.exists?(id: record.id)
  end

  # A director may issue credentials for staff, but cannot administer a login.
  # Check the initiating event again at delivery and activation.
  class DirectorScope < ApplicationPolicy::Scope
    def resolve
      return Person.none unless user&.active_for_authentication? && user.person_id.present?

      directed = Event.where(activity_director_id: user.person_id)
      staff = StaffAssignment.where(event_id: directed.where(id: scope.id).select(:id))
      permitted_roles = RoleAssignment.where(role: "viewer", event_id: directed.select(:id))
      Person.where(id: staff.select(:person_id)).where.not(id: user.person_id)
        .where.not(id: RoleAssignment.where.not(id: permitted_roles.select(:id)).select(:person_id))
        .where.not(id: StaffAssignment.where.not(event_id: directed.select(:id)).select(:person_id))
        .where.not(id: Event.where.not(activity_director_id: nil).select(:activity_director_id))
    end
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none unless access.administrator?
      others = scope.where.not(id: user.person_id)
      return others if access.global_admin?

      events = access.events(:admin).select(:id)
      grants = access.managed_assignments.select(:id)
      # All positions and grants matter, even when the directory is filtered to one event.
      candidates = others.where(capid: members.select(:capid))
        .or(others.where(id: StaffAssignment.where(event_id: events).select(:person_id)))
        .or(others.where(id: Event.where(id: events).select(:activity_director_id)))
        .or(others.where(id: RoleAssignment.where(id: grants).select(:person_id)))
      candidates.where.not(id: RoleAssignment.where.not(id: grants).select(:person_id))
        .where.not(id: StaffAssignment.where.not(event_id: events).select(:person_id))
        .where.not(id: Event.where.not(id: events).where.not(activity_director_id: nil).select(:activity_director_id))
    end

    def members
      return CAPWATCH::Member.all if access.global_admin?

      CAPWATCH::Member.where(orgid: access.organizations(:admin).select(:orgid))
    end
  end
end
