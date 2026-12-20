class RoleAssignmentPolicy < ApplicationPolicy
  def index?
    access.administrator?
  end

  def create?
    return false if record.role == "sysop" && record.scope_type != "global"

    case record.scope_type
    when "global" then access.global_admin?
    when "organization" then access.organizations(:admin).exists?(orgid: record.orgid)
    when "event" then access.events(:admin).exists?(id: record.event_id)
    else false
    end
  end

  def destroy?
    return false if record.scope_type == "global" && record.role == "admin" && record.person_id == user&.person_id

    access.managed_assignments.exists?(id: record.id)
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.merge(access.managed_assignments)
    end
  end
end
