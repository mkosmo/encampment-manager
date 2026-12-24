class Reports::FlightRoster
  Row = Data.define(:name, :capid, :role, :bed, :restricted, :no_show)
  Flight = Data.define(:name, :staff, :students)

  attr_reader :options, :selected, :flights, :signed_in, :dorms

  def initialize(event, policy, filters)
    @event = event
    @policy = policy
    @selected = filters[:organization_id].presence
    @dorms = filters[:dorms] != "0"
    @signed_in = filters[:signed_in] == "1" && policy.manage_roster?
    @flights = build_flights(flight_paths)
  end

  private
    # Group by IDs, since two squadrons may both have an Alpha Flight.
    def flight_paths
      paths = @event.event_organizations.paths
      units = @event.event_organizations
      coverage = @policy.operations.report_units("flight_rosters")
      units = units.where(id: coverage.to_a) if coverage
      parents = units.pluck(:id, :parent_id).to_h
      branches = Hash.new { |hash, key| hash[key] = [] }
      flights = units.where(student_assignable: true).ids
      flights.each do |flight|
        id = flight
        while parents.key?(id)
          branches[id] << flight
          id = parents[id]
        end
      end
      @options = paths.select { |id, _| branches.key?(id) }
      raise ActiveRecord::RecordNotFound if selected && !options.key?(selected)

      ids = (selected ? branches.fetch(selected) : flights).to_set
      options.select { |id, _| ids.include?(id) }
    end

    def build_flights(paths)
      students = @event.students.where(event_organization_id: paths.keys, slotted: [ true, nil ])
      staff = @event.staff_assignments.where(event_organization_id: paths.keys)
      if signed_in
        ids = @event.attendees.where(status: %w[present away]).select(:person_id)
        students = students.where(person_id: ids)
        staff = staff.where(person_id: ids)
      end
      students = students.includes(person: :capwatch_member).order(:last_name, :first_name, :id).to_a
      staff = staff.includes(person: :capwatch_member).to_a
      load_access((students + staff).map(&:person_id).uniq)
      by_unit = students.group_by(&:event_organization_id)
      positions = staff.group_by(&:event_organization_id)
      paths.filter_map do |id, name|
        roles = positions.fetch(id, []).group_by(&:person_id)
        leaders = roles.values.map do |jobs|
          role = jobs.filter_map(&:title).uniq.sort.join(" / ").presence || "Staff"
          person = jobs.first.person
          row(person, person.staff_name, role)
        end.sort_by(&:name)
        cadets = by_unit.fetch(id, []).filter_map do |student|
          row(student.person, student.display_name) unless roles.key?(student.person_id)
        end
        Flight.new(name, leaders, cadets) if leaders.any? || cadets.any?
      end
    end

    def load_access(ids)
      @full = @policy.manage_roster?
      @details = Set.new
      @no_shows = Set.new
      @event.attendees.where(person_id: ids).pluck(:person_id, :status, :cadet).each do |id, status, cadet|
        @details << id if @policy.operations.allows?("details", id)
        @no_shows << id if cadet && status == "absent"
      end
      @housing = @policy.housing?
      return unless dorms

      @beds = @event.dorm_beds.where(person_id: @housing ? ids : @details.to_a)
        .where(dorm_room_id: @policy.visible_rooms.select(:id))
        .includes(dorm_room: :dorm_building).index_by(&:person_id)
    end

    def row(person, name, role = nil)
      details = @full || @details.include?(person.id)
      capid = person.capid if details || role.nil?
      Row.new(name, capid, role, @beds&.[](person.id), !@housing && !details, @no_shows.include?(person.id))
    end
end
