class Reports::Housing
  FORMATS = {
    "portrait" => "Letter · 8.5 × 11 in · Portrait",
    "landscape" => "Letter · 11 × 8.5 in · Landscape",
    "half" => "Half sheet · 8.5 × 5.5 in · Two per Letter sheet",
    "label" => "4 × 6 label · 100 × 150 mm"
  }.freeze
  CARD_CAPACITY = { "portrait" => 10, "landscape" => 6, "half" => 4, "label" => 5 }.freeze
  Card = Data.define(:building, :room, :beds, :part, :parts)
  Occupant = Data.define(:name, :capid, :assignment, :off_roster)
  attr_reader :options, :selection, :occupied_only, :buildings, :occupants

  def initialize(event, selection, occupied_only:)
    @event = event
    @selection = selection
    @occupied_only = occupied_only
    @options = {}
    @buildings = {}
    event.dorm_buildings.includes(dorm_rooms: :dorm_beds).sort_by { |b| sort_key(b.name) }.each do |building|
      rooms = building.dorm_rooms.sort_by { |room| sort_key(room.name) }
      @options[building.id] = "Building #{building.name}"
      rooms.each { |room| @options[room.id] = "#{building.name} › Room #{room.name}" }
      rooms.select! { |room| room.id == selection } if selection && selection != building.id
      rooms.select! { |room| room.dorm_beds.any?(&:person_id) } if occupied_only
      @buildings[building] = rooms if rooms.any?
    end
    raise ActiveRecord::RecordNotFound if selection && !options.key?(selection)

    ids = buildings.values.flatten.flat_map { |room| room.dorm_beds.filter_map(&:person_id) }.uniq
    @occupants = ids.empty? ? {} : load_occupants(ids)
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
    def sort_key(name)
      name.downcase.gsub(/\d+/) { |number| number.rjust(40, "0") }
    end

    def load_occupants(ids)
      names = DormBed.occupant_names(@event, ids, include_capid: false)
      units = @event.event_organizations.pluck(:id, :name).to_h
      students = @event.students.where(person_id: ids, slotted: [ true, nil ]).pluck(:person_id, :event_organization_id).to_h
      staff = @event.staff_assignments.where(person_id: ids).pluck(:person_id, :event_organization_id, :title).group_by(&:first)
      Person.where(id: ids).pluck(:id, :capid).to_h do |id, capid|
        roles = staff.fetch(id, [])
        labels = roles.filter_map { |_, org_id, title| units[org_id] || title }.uniq.sort
        labels.unshift("Activity director") if id == @event.activity_director_id
        assignment = units[students[id]] || labels.join(" / ").presence
        off_roster = !students.key?(id) && roles.empty? && id != @event.activity_director_id
        [ id, Occupant.new(names.fetch(id), capid, assignment, off_roster) ]
      end
    end
end
