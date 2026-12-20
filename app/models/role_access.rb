# Effective permissions follow the current CAPWATCH hierarchy, not the member's home unit.
class RoleAccess
  def initialize(user)
    @person = user.person if user&.active_for_authentication?
  end

  def sysop?
    @person.present? && @person.role_assignments.exists?(scope_type: "global", role: "sysop")
  end

  def global_admin?
    grants(:admin).exists?(scope_type: "global")
  end

  def administrator?
    global_admin? || organizations(:admin).exists? || events(:admin).exists?
  end

  def organizations(permission = :view)
    roles = grants(permission)
    return CAPWATCH::Organization.all if roles.exists?(scope_type: "global")

    roots = roles.where(scope_type: "organization").select(:orgid)
    CAPWATCH::Organization.including_descendants_of(roots)
  end

  def events(permission = :view)
    roles = grants(permission)
    return Event.all if roles.exists?(scope_type: "global")

    direct = roles.where(scope_type: "event").select(:event_id)
    visible = Event.where(id: direct).or(Event.where(orgid: organizations(permission).select(:orgid)))
    return visible unless permission == :view && @person

    visible.or(Event.where(activity_director_id: @person.id))
      .or(Event.where(id: @person.staff_assignments.select(:event_id)))
  end

  def managed_positions
    return StaffAssignment.none unless @person

    @person.staff_assignments.joins(:direct_reports).distinct
  end

  def managed_assignments
    return RoleAssignment.all if global_admin?

    RoleAssignment.where(orgid: organizations(:admin).select(:orgid))
      .or(RoleAssignment.where(event_id: events(:admin).select(:id)))
  end

  private
    def grants(permission)
      allowed = { view: %w[admin viewer], admin: %w[admin] }.fetch(permission)
      return RoleAssignment.none unless @person

      @person.role_assignments.where(role: allowed)
    end
end
