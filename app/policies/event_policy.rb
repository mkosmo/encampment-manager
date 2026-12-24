class EventPolicy < ApplicationPolicy
  # Signed-in users without grants see an empty dashboard.
  def index?
    user&.active_for_authentication?
  end

  def show?
    access.events.exists?(id: record.id)
  end

  def new?
    access.organizations(:admin).exists?
  end

  def create?
    access.organizations(:admin).exists?(orgid: record.orgid)
  end

  def update?
    access.events(:admin).exists?(id: record.id)
  end

  def manage_staff?
    record.activity_director_id.present? && manage_roster?
  end

  def manage_roster?
    return @manage_roster if defined?(@manage_roster)

    @manage_roster = update? || (user&.active_for_authentication? && user.person_id.present? &&
      user.person_id == record.activity_director_id)
  end

  def edit_staff_contact?(person)
    manage_roster? || user.person_id == person.id
  end

  def manage_permissions? = manage_roster?

  def test_print? = operations.allows?("print")

  def operations
    @operations ||= EventAccess.new(record, user&.active_for_authentication? ? user.person : nil, full: manage_roster?)
  end

  def manage_training? = operations.allows?("manage_training")

  def training_draft?
    manage_training? || (show? && record.staff_assignments.exists?(person_id: user.person_id))
  end

  def manage_safety? = operations.allows?("manage_safety")
  def audit_log? = operations.allows?("audit_log")
  def command_dashboard? = operations.allows?("command_dashboard")
  def my_unit? = my_unit_roots.any?

  # Unit and tree grants already fall within approved assignments. Event-wide
  # delegation expands the picker without expanding attendance authority.
  def view_all_units?
    operations.sources["view_unit_rosters"].any? { |source| source.units.nil? }
  end

  def my_unit_roots
    return [] unless user&.active_for_authentication? && user.person_id.present?

    return record.event_organizations.where(parent_id: nil).pluck(:id) if view_all_units?

    attendance_roots
  end

  def attendance_roots
    @attendance_roots ||= if user.person_id == record.activity_director_id
      record.event_organizations.where(parent_id: nil).pluck(:id)
    else
      record.staff_assignments.where(person_id: user.person_id, access_approved: true)
        .where.not(event_organization_id: nil).distinct.pluck(:event_organization_id)
    end
  end

  def accountability? = operations.allows?("dashboard")
  def lock_shirt_sizes? = operations.allows?("lock_shirt_sizes")
  def manage_meals? = operations.allows?("manage_meals")
  def count_meals? = manage_meals? || operations.allows?("count_meals")
  def meal_headcounts? = operations.allows?("meal_headcounts")
  def housing? = operations.allows?("housing")

  def privileged_rooms? = operations.allows?("privileged_rooms")

  def visible_rooms
    rooms = record.dorm_rooms
    privileged_rooms? ? rooms : rooms.where(privileged: false)
  end

  def logistics? = operations.allows?("equipment")
  def windows? = operations.allows?("windows")
  def checks? = operations.allows?("checks")
  def delete_checks? = operations.allows?("delete_checks")
  def export? = operations.allows?("export")

  def reports? = show?
  def flight_rosters? = operations.allows?("flight_rosters")
  def dormitory_rosters? = operations.allows?("dormitory_rosters")
  def lost_keys? = operations.allows?("lost_keys")
  def door_cards? = operations.allows?("door_cards")
  def shirt_order? = operations.allows?("shirt_order")
  def shirt_distribution? = operations.allows?("shirt_distribution")

  def view_roster?
    manage_roster? || roster_organization_ids.any?
  end

  def visible_students
    return record.students if manage_roster?

    record.students.where(event_organization_id: roster_organization_ids)
  end

  def staff_notes?(person_id, manager_id)
    manage_reports?(manager_id) || operations.allows?("details", person_id) || operations.allows?("member_notes", person_id)
  end

  def notes_summary?
    show? && note_member_ids.any?
  end

  # Resolve once per request so the report and individual records share the same access rules.
  def note_member_ids
    @note_member_ids ||= begin
      ids = visible_students.pluck(:person_id).to_set
      if operations.allows?("member_notes")
        candidates = record.students.pluck(:person_id) + record.attendees.pluck(:person_id) + [ record.activity_director_id ]
        candidates.compact.uniq.each { |id| ids.add(id) if operations.allows?("member_notes", id) }
      end
      if operations.allows?("details")
        candidates = record.attendees.pluck(:person_id) << record.activity_director_id
        candidates.compact.each { |id| ids.add(id) if operations.allows?("details", id) }
      end
      record.staff_assignments.pluck(:person_id, :manager_id).each do |id, manager_id|
        ids.add(id) if staff_notes?(id, manager_id)
      end
      ids
    end
  end

  def member_notes?(person_id)
    note_member_ids.include?(person_id)
  end

  def note_classifications(person_id)
    return [] unless member_notes?(person_id)

    classes = [ "general" ]
    classes << "senior" if user.person&.capwatch_member&.record_type.to_s.strip.casecmp?("SENIOR")
    classes << "health_services" if operations.allows?("health_services", person_id)
    classes << "privileged" if operations.allows?("privileged_notes", person_id)
    classes
  end

  def roster_organization_ids
    return [] unless user&.active_for_authentication? && user.person_id.present?

    @roster_organization_ids ||= begin
      ids = record.staff_assignments.where(person_id: user.person_id).where.not(event_organization_id: nil)
        .pluck(:event_organization_id)
      children = record.event_organizations.pluck(:parent_id, :id).group_by(&:first)
      visible = Set.new
      until ids.empty?
        id = ids.pop
        next unless visible.add?(id)

        children.fetch(id, []).each { |_, child| ids << child }
      end
      visible.to_a
    end
  end

  def managed_position_ids
    @managed_position_ids ||= access.managed_positions.where(event_id: record.id).pluck(:id)
  end

  def manage_reports?(position_id)
    manage_staff? || managed_position_ids.include?(position_id)
  end

  def staff_editor?
    manage_staff? || managed_position_ids.any?
  end

  def manage_owner?
    access.organizations(:admin).exists?(orgid: record.orgid_in_database)
  end

  def transfer?
    manage_owner? && access.organizations(:admin).exists?(orgid: record.orgid)
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.merge(access.events)
    end
  end
end
