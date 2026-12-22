# Resolve only named relationships on this page. Historical names come from
# the authorized history before action, date and record filters are applied.
class AuditReferences
  TYPES = {
    "event_id" => "Event", "attendance_check_id" => "AttendanceCheck",
    "attendee_id" => "Attendee", "user_id" => "User", "person_id" => "Person",
    "meal_id" => "Meal", "arrival_window_id" => "ArrivalWindow", "arrived_window_id" => "ArrivalWindow",
    "event_organization_id" => "EventOrganization", "event_department_id" => "EventDepartment",
    "dorm_building_id" => "DormBuilding", "dorm_room_id" => "DormRoom",
    "event_permission_set_id" => "EventPermissionSet", "event_permission_group_id" => "EventPermissionGroup"
  }.freeze
  CONTEXT = {
    "AttendanceEntry" => %w[attendance_check_id attendee_id],
    "AttendeeMovement" => %w[attendee_id],
    "MealEntry" => %w[meal_id attendee_id]
  }.freeze

  def initialize(history, rows)
    @links = Hash.new { |h, id| h[id] = {} }
    ids = Hash.new { |h, type| h[type] = Set.new }
    PaperTrail::VersionAssociation.where(version_id: rows.map(&:id), foreign_key_name: TYPES.keys)
      .pluck(:version_id, :foreign_key_name, :foreign_key_id).each do |version, field, id|
        @links[version][field] = id
        ids[TYPES.fetch(field)].add(id)
      end
    rows.each do |row|
      row.changeset.to_h.each do |field, pair|
        ids[TYPES.fetch(field)].merge(pair.compact) if supported?(row, field)
      end
    rescue Psych::Exception, ArgumentError
      next
    end
    @users = User.where(id: ids.delete("User")).includes(person: :capwatch_member).index_by(&:id)
    @people = Person.where(id: ids.delete("Person")).includes(:capwatch_member).index_by(&:id)
    @names = Hash.new { |h, key| h[key] = [] }
    history.where(item_type: ids.keys, item_id: ids.values.flat_map(&:to_a))
      .where("object_changes LIKE ?", "%name:%").order(:created_at, :id).each do |version|
        pair = version.changeset&.fetch("name", nil)
        next unless pair

        @names[[ version.item_type, version.item_id ]] << [ version.created_at, pair.last || pair.first ]
      rescue Psych::Exception, ArgumentError
        next
      end
  end

  def attendee_identity(row)
    person = @people[@links[row.id]["person_id"]]
    name = person&.display_name
    capid = person&.capid
    if name.blank? || person.nil?
      snapshot = row.object.present? ? PaperTrail.serializer.load(row.object) : {}
      name ||= row.changeset&.dig("name", 1) || snapshot["name"]
      capid ||= row.changeset&.dig("capid", 1) || snapshot["capid"]
    end
    [ ("CAPID #{capid}" if capid.present?), name ].compact_blank.join(" · ").presence
  rescue Psych::Exception, ArgumentError
    person&.display_name
  end

  def supported?(row, field)
    AuditLog::VALUES.key?(row.item_type) && TYPES.key?(field)
  end

  def context(row, fields)
    CONTEXT.fetch(row.item_type, []).filter_map do |field|
      id = @links[row.id][field]
      [ field.humanize, [ label(row, field, id) ] ] if id && !fields.key?(field)
    end
  end

  def label(row, field, id)
    return if id.blank?

    type = TYPES.fetch(field)
    name = case type
    when "User" then @users[id]&.person&.staff_name
    when "Person" then @people[id]&.staff_name
    else @names[[ type, id ]].reverse_each.find { |time, _| time <= row.created_at }&.last
    end
    name.presence || "#{type.underscore.humanize} #{id.first(8)}"
  end
end
