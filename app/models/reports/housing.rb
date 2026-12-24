class Reports::Housing
  FORMATS = {
    "portrait" => "Letter · 8.5 × 11 in · Portrait",
    "landscape" => "Letter · 11 × 8.5 in · Landscape",
    "half" => "Half sheet · 8.5 × 5.5 in · Two per Letter sheet",
    "label" => "4 × 6 label · 100 × 150 mm"
  }.freeze
  CARD_CAPACITY = { "portrait" => 10, "landscape" => 6, "half" => 4, "label" => 5 }.freeze
  Card = Data.define(:building, :room, :beds, :part, :parts)
  Occupant = Data.define(:name, :capid, :assignment, :off_roster, :attendee_type, :gender)
  COLUMNS = {
    "room" => "Room", "suite" => "Suite", "status" => "Room status", "bed" => "Bed",
    "name" => "Grade & name", "capid" => "CAPID", "assignment" => "Assignment", "type" => "Attendee type",
    "gender" => "Gender (M/F)"
  }.freeze
  DEFAULT_COLUMNS = (COLUMNS.keys - %w[type gender]).freeze
  AUDIENCES = { "both" => "Both", "students" => "Students", "staff" => "Staff" }.freeze
  attr_reader :options, :selection, :occupied_only, :buildings, :occupants
  attr_reader :organization_id, :audience, :roommates, :show_unavailable, :show_privileged

  def initialize(event, selection, occupied_only:, visible_rooms:, units:, organization_id: nil, audience: "both",
    roommates: true, show_unavailable: true, show_privileged: true, include_gender: false)
    @event = event
    @include_gender = include_gender
    raise ActiveRecord::RecordNotFound unless AUDIENCES.key?(audience)

    @audience = audience
    @units = units
    @organization_id = organization_id
    raise ActiveRecord::RecordNotFound if organization_id && !organizations.key?(organization_id)

    @show_privileged = show_privileged
    @show_unavailable = show_unavailable
    @roommates = roommates
    @selection = selection
    @occupied_only = occupied_only
    @options = {}
    @buildings = {}

    # Authorize rooms before applying the narrower user filters. Roommates can
    # expand the bed list within a matching room, never the list of rooms.
    people = assigned_people(units) if units
    if organization_id || single_type?
      matching_people = assigned_people(organization_id ? selected_units : units, audience)
    end
    if limited_to_unit?
      @visible_people = matching_people || people
    elsif single_type?
      @visible_people = (organization_id || scoped?) ? assigned_people(nil, audience) : matching_people
    end
    by_building = visible_rooms.preload(:dorm_building, :dorm_beds).group_by(&:dorm_building)
    by_building.sort_by { |building, _| sort_key(building.name) }.each do |building, rooms|
      rooms.sort_by! { |room| sort_key(room.name) }
      if people
        rooms.select! { |room| room.dorm_beds.any? { |bed| people.include?(bed.person_id) } }
        next if rooms.empty?
      end
      @options[building.id] = "Building #{building.name}"
      rooms.each { |room| @options[room.id] = "#{building.name} › Room #{room.name}" }
      rooms.reject!(&:privileged?) unless show_privileged
      rooms.reject! { |room| room.status == "unavailable" } unless show_unavailable
      if matching_people
        rooms.select! { |room| room.dorm_beds.any? { |bed| matching_people.include?(bed.person_id) } }
      end
      rooms.select! { |room| room.id == selection } if selection && selection != building.id
      rooms.select! { |room| room.dorm_beds.any?(&:person_id) } if occupied_only
      @buildings[building] = rooms if rooms.any?
    end
    raise ActiveRecord::RecordNotFound if selection && !options.key?(selection)

    ids = buildings.values.flatten.flat_map { |room| beds_for(room).filter_map(&:person_id) }.uniq
    @occupants = ids.empty? ? {} : load_occupants(ids)
  end

  def organizations
    @organizations ||= @event.event_organizations.paths.select { |id, _| !@units || @units.include?(id) }
  end

  def scoped? = !@units.nil?
  def single_type? = audience != "both"
  def limited_to_unit? = !roommates && (organization_id.present? || scoped?)
  def filtered_beds? = !@visible_people.nil?

  def beds_for(room)
    return room.dorm_beds unless filtered_beds?

    room.dorm_beds.select { |bed| @visible_people.include?(bed.person_id) }
  end

  def roster_row(room, bed)
    occupant = occupants[bed.person_id]
    {
      "room" => room.name, "suite" => room.suite, "status" => DormRoom::STATUSES.fetch(room.status),
      "bed" => bed.number, "name" => occupant ? occupant.name : "Vacant", "capid" => occupant&.capid,
      "assignment" => occupant&.off_roster ? "Off roster" : occupant&.assignment, "type" => occupant&.attendee_type,
      "gender" => occupant&.gender
    }
  end

  def cards(format)
    buildings.flat_map do |building, rooms|
      rooms.flat_map do |room|
        groups = room.dorm_beds.each_slice(CARD_CAPACITY.fetch(format)).to_a
        groups.each_with_index.map { |beds, i| Card.new(building, room, beds, i + 1, groups.size) }
      end
    end
  end

  private
    def selected_units
      children = @event.event_organizations.pluck(:parent_id, :id).group_by(&:first)
      ids = [ organization_id ]
      ids.each { |id| ids.concat(children.fetch(id, []).map(&:last)) }
      ids & organizations.keys
    end

    def assigned_people(units, type = "both")
      people = Set.new
      if type != "students"
        staff = @event.staff_assignments
        staff = staff.where(event_organization_id: units.to_a) if units
        people.merge(staff.pluck(:person_id))
        people.add(@event.activity_director_id) unless units
      end
      if type != "staff"
        students = @event.students.where(slotted: [ true, nil ])
        students = students.where(event_organization_id: units.to_a) if units
        people.merge(students.pluck(:person_id))
      end
      people.delete(nil)
    end

    def sort_key(name)
      name.downcase.gsub(/\d+/) { |number| number.rjust(40, "0") }
    end

    def attendee_type(person, student)
      return "Student" if student
      return "Cadre" if person.capwatch_member&.record_type == "CADET" || person.rank.to_s.upcase.start_with?("C/")
      return "Senior" if person.capwatch_member&.record_type == "SENIOR" || person.rank.present?

      "Staff"
    end

    def gender_code(value)
      case value.to_s.strip.upcase
      when "M", "MALE" then "M"
      when "F", "FEMALE" then "F"
      end
    end

    def occupant_genders(people, student_ids)
      genders = people.transform_values { |person, _| gender_code(person.capwatch_member&.gender) }
      missing = student_ids.reject { |id| genders[id] }
      if missing.any?
        @event.students.where(person_id: missing).select(:person_id, :registration_data).each do |student|
          genders[student.person_id] = gender_code(student.registration_fields["Gender"])
        end
      end
      genders
    end

    def load_occupants(ids)
      people = DormBed.occupant_details(@event, ids)
      units = @event.event_organizations.pluck(:id, :name).to_h
      students = @event.students.where(person_id: ids, slotted: [ true, nil ]).pluck(:person_id, :event_organization_id).to_h
      staff = @event.staff_assignments.where(person_id: ids).pluck(:person_id, :event_organization_id, :title).group_by(&:first)
      genders = @include_gender ? occupant_genders(people, students.keys) : {}
      people.to_h do |id, (person, name)|
        roles = staff.fetch(id, [])
        labels = roles.filter_map { |_, org_id, title| units[org_id] || title }.uniq.sort
        labels.unshift("Activity director") if id == @event.activity_director_id
        assignment = units[students[id]] || labels.join(" / ").presence
        off_roster = !students.key?(id) && roles.empty? && id != @event.activity_director_id
        type = attendee_type(person, students.key?(id)) unless off_roster
        [ id, Occupant.new(name, person.capid, assignment, off_roster, type, genders[id]) ]
      end
    end
end
