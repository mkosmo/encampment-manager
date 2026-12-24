# Request-local authorization for one staff member at one event.
class EventAccess
  Grant = EventPermissionGrant
  Source = Data.define(:grant, :units)
  attr_reader :sources

  def initialize(event, person, full: false)
    @event = event
    @full = full
    @sources = Hash.new { |hash, key| hash[key] = [] }
    @director = person.present? && person.id == event.activity_director_id
    return unless person

    positions = event.staff_assignments.where(person_id: person.id, access_approved: true).to_a
    return if positions.empty? && !@director

    targets = Hash.new { |hash, key| hash[key] = [] }
    targets["person:#{person.id}"] << nil if @director
    group = case person.capwatch_member&.record_type.to_s.strip.upcase
    when "CADET" then "cadre"
    when "SENIOR" then "senior"
    end
    positions.each do |position|
      recipients(position, group).push("person:#{person.id}").each do |key|
        targets[key] << position.event_organization_id
      end
    end
    group_ids = event.event_permission_group_memberships.where(person_id: person.id).pluck(:event_permission_group_id)
    group_ids.each { |id| targets["group:#{id}"] = positions.map(&:event_organization_id) }
    event.event_permission_grants.where(recipient: targets.keys).includes(event_permission_set: :entries).each do |grant|
      units = units_for(grant.coverage, targets.fetch(grant.recipient))
      next if units&.empty?

      source = Source.new(grant, units)
      keys = grant.capabilities.to_set
      Grant::INDIVIDUAL_ONLY.each do |key|
        keys.delete(key) unless grant.recipient == "person:#{person.id}" && grant.capability == key && !units
      end
      keys.add("equipment") if keys.include?("equipment_directory") || keys.intersect?(Grant::EQUIPMENT.to_set)
      keys.add("details") if keys.include?("override_sign_in")
      operational = keys.to_a - Grant::EQUIPMENT - Grant::EXPLICIT - Grant::REPORTS.keys - %w[manage_safety audit_log manage_training command_dashboard lock_shirt_sizes housing count_meals manage_meals]
      keys.add("dashboard") if operational.any?
      keys.add("details") if (operational - %w[dashboard export checks delete_checks]).any?
      keys.each { |key| @sources[key] << source }
    end
  end

  def full?
    @full
  end

  def allows?(key, person_id = nil)
    return false unless Grant::CAPABILITIES.key?(key)
    # Ordering is reserved to the director unless explicitly delegated.
    return @director || sources[key].any? if key == "lock_shirt_sizes"
    return true if @director && %w[privileged_notes privileged_rooms override_sign_in].include?(key)
    return sources[key].any? if Grant::INDIVIDUAL_ONLY.include?(key)
    if person_id && Grant::EQUIPMENT.include?(key)
      ids = person_ids(key)
      return ids.nil? || ids.include?(person_id)
    end
    return true if full? && !Grant::EXPLICIT.include?(key)

    sources[key].any? { |source| !person_id || !source.units || source.units.intersect?(memberships[person_id]) }
  end

  # Reports use their own grant coverage, independent of operational access.
  def report_units(key)
    Grant::REPORTS.fetch(key)
    return nil if full? || sources[key].any? { |source| source.units.nil? }

    sources[key].each_with_object(Set.new) { |source, ids| ids.merge(source.units) }
  end

  # nil means unrestricted within the caller's base scope. Logistics starts
  # from the directory, so even event-wide access needs a participant boundary.
  def person_ids(key)
    return allows?(key) ? nil : [] if key == "lock_shirt_sizes"
    return allows?(key) ? nil : [] if Grant::INDIVIDUAL_ONLY.include?(key)
    if (full? && !Grant::EXPLICIT.include?(key)) || sources[key].any? { |source| !source.units }
      return logistics_ids if Grant::EQUIPMENT.include?(key) && !allows?("equipment_directory")
      return
    end

    units = sources[key].each_with_object(Set.new) { |source, result| result.merge(source.units) }
    ids = memberships.filter_map { |id, ids| id if units.intersect?(ids) }
    Grant::EQUIPMENT.include?(key) ? ids & logistics_ids : ids
  end

  def key_recipients
    allows?("equipment_directory") ? Person.all : Person.where(id: logistics_ids)
  end

  private
    def logistics_ids
      @logistics_ids ||= [
        @event.activity_director_id,
        *@event.staff_assignments.distinct.pluck(:person_id),
        *@event.students.where(slotted: [ true, nil ]).pluck(:person_id),
        *@event.attendees.pluck(:person_id)
      ].compact.uniq
    end

    def memberships
      @memberships ||= begin
        result = Hash.new { |hash, key| hash[key] = Set.new }
        [ @event.students, @event.staff_assignments ].each do |records|
          records.where.not(event_organization_id: nil).pluck(:person_id, :event_organization_id).each do |person_id, id|
            result[person_id] << id
          end
        end
        result
      end
    end

    def recipients(position, group)
      result = [ "staff", group ].compact
      result << "organization:#{position.event_organization_id}" if position.event_organization_id
      cursor = position
      department = nil
      seen = Set.new
      while cursor && seen.add?(cursor.id)
        department ||= cursor.event_department_id
        result << "branch:#{cursor.id}"
        cursor = cursor.manager_id && hierarchy[cursor.manager_id]
      end
      result << "department:#{department}" if department
      result
    end

    def hierarchy
      @hierarchy ||= @event.staff_assignments.index_by(&:id)
    end

    def units_for(coverage, ids)
      return if coverage == "event"

      units = ids.compact.to_set
      if coverage == "tree"
        @children ||= @event.event_organizations.pluck(:parent_id, :id).group_by(&:first)
        pending = units.to_a
        until pending.empty?
          @children.fetch(pending.pop, []).each { |_, child| pending << child if units.add?(child) }
        end
      end
      units
    end
end
