class AuditLog
  SORTS = {
    "Newest first" => "newest", "Oldest first" => "oldest",
    "Record type A–Z" => "type", "Action A–Z" => "action"
  }.freeze
  LIMITS = [ 25, 50, 100 ].freeze
  ACTIONS = { "create" => "Created", "update" => "Updated", "destroy" => "Deleted" }.freeze
  # Never render arbitrary version values, serialized objects or credentials.
  VALUES = {
    "ArrivalWindow" => %w[name opened_at closed_at],
    "EventPermissionGroup" => %w[name],
    "EventPermissionSet" => %w[name],
    "Event" => %w[name start_date end_date training_mode training_published_at published_training_mode
      roster_frozen_at processing_started_at accountability_phase shirt_sizes_locked_at meal_time_zone
      checklist_barcode_type luggage_barcode_type metar_station weather_latitude weather_longitude forecast_days_before forecast_days_after],
    "EventDepartment" => %w[name],
    "ApparelExclusion" => %w[item_key],
    "StaffShirtSize" => %w[size],
    "EquipmentIssue" => %w[item quantity returnable returned_at],
    "MealEntry" => %w[quantity voided_at],
    "DormBuilding" => %w[name],
    "RoomKey" => %w[number],
    "RoomKeyLoan" => %w[returned_at lost_at],
    "RoomKeyLoss" => %w[found_at destination],
    "DormBed" => %w[number],
    "RoleAssignment" => %w[role scope_type orgid],
    "User" => %w[account_state sign_in_count failed_attempts current_sign_in_at last_sign_in_at remember_created_at
      locked_at confirmed_at password_changed_at otp_required_for_login reset_password_sent_at confirmation_sent_at],
    "AccountInvitation" => %w[status],
    "EventPermissionGrant" => %w[capability coverage],
    "EventPermissionSetEntry" => %w[capability],
    "StaffAssignment" => %w[title department access_approved],
    "EventOrganization" => %w[name student_assignable],
    "Attendee" => %w[name status assignment organization student cadet expected_late last_seen_at return_due_at signed_in_at signed_out_at],
    "AttendeeMovement" => %w[action return_due_at],
    "AttendanceEntry" => %w[status confirmed_at],
    "AttendanceCheck" => %w[name closed_at],
    "Meal" => %w[name on_site closed_at guests],
    "ScheduledMeal" => %w[name guests starts_at ends_at finished_at],
    "DormRoom" => %w[name suite status],
    "Student" => %w[slotted registration_status shirt_size shirt_size_override],
    "TrainingSession" => %w[title code additional_codes starts_at ends_at credit_minutes published]
  }.freeze

  attr_reader :page, :rows, :actors, :types, :error

  def initialize(scope, filters, number, viewer:)
    @viewer = viewer
    @types = scope.distinct.order(:item_type).pluck(:item_type)
    ids = scope.distinct.pluck(:whodunnit).compact.select { |id| id.match?(/\A\h{8}-(?:\h{4}-){3}\h{12}\z/) }
    @actors = User.where(id: ids).includes(person: :capwatch_member).to_h do |actor|
      [ actor.id, actor.person&.staff_name || "User #{actor.id.first(8)}" ]
    end
    @history = scope
    scope = filter(scope, filters)
    limit = filters[:limit].to_i.presence_in(LIMITS) || LIMITS.first
    @page = Pagy::Offset.new(count: scope.count, page: [ number.to_s.to_i, 1 ].max, limit: limit)
    @page = Pagy::Offset.new(count: page.count, page: page.last, limit: limit) unless page.in_range?
    @rows = scope.order(order(filters[:sort])).limit(page.limit).offset(page.offset).to_a
  end

  # Nested records have a version link to their parent rather than to the event.
  def self.parent_links(links)
    links.joins("INNER JOIN versions parents ON parents.item_id = version_associations.foreign_key_id::text AND parents.item_type = version_associations.foreign_type")
      .where(foreign_key_name: %w[attendee_id attendance_check_id meal_id dorm_building_id event_permission_set_id event_permission_group_id])
  end

  def event_id(row)
    return row.item_id if row.item_type == "Event"

    @event_ids ||= begin
      links = PaperTrail::VersionAssociation.where(version_id: rows.map(&:id))
      direct = links.where(foreign_type: "Event").pluck(:version_id, :foreign_key_id).to_h
      nested = self.class.parent_links(links.where.not(version_id: direct.keys))
        .joins("INNER JOIN version_associations owner ON owner.version_id = parents.id")
        .where(owner: { foreign_type: "Event", foreign_key_name: "event_id" })
        .distinct.pluck("version_associations.version_id", "owner.foreign_key_id").to_h
      direct.merge(nested)
    end
    @event_ids[row.id]
  end

  def actor_name(row)
    return actors[row.whodunnit] if actors.key?(row.whodunnit)

    case row.whodunnit
    when "meal-scheduler" then "Meal scheduler"
    when /\Ainvitation:/ then "Invitation acceptance"
    when nil, "" then "Unattributed"
    else "Unknown actor"
    end
  end

  def attendee_identity(row)
    references.attendee_identity(row) if row.item_type == "Attendee"
  end

  def account_name(row)
    return unless row.item_type == "User"

    @account_names ||= begin
      ids = rows.select { |version| version.item_type == "User" }.map(&:id)
      links = PaperTrail::VersionAssociation.where(version_id: ids, foreign_key_name: "person_id", foreign_type: "Person")
        .pluck(:version_id, :foreign_key_id).to_h
      people = Person.where(id: links.values).includes(:capwatch_member).index_by(&:id)
      links.transform_values { |id| people[id]&.staff_name }
    end
    @account_names[row.id]
  end

  def visible_note(row)
    return unless row.item_type == "MemberNote"

    @notes ||= begin
      ids = rows.select { |version| version.item_type == "MemberNote" }.map(&:item_id)
      MemberNote.where(id: ids).select(:id, :person_id, :author_id, :event_id, :classification)
        .preload(:event, person: :capwatch_member, author: { person: :capwatch_member }).index_by(&:id)
    end
    note = @notes[row.item_id]
    return unless note && note.event_id == event_id(row)

    @note_policies ||= {}
    policy = @note_policies[note.event_id] ||= EventPolicy.new(@viewer, note.event)
    allowed = policy.note_classifications(note.person_id)
    classes = Array(row.changeset&.fetch("classification", nil)).compact
    note if allowed.include?(note.classification) && (classes - allowed).empty?
  rescue Psych::Exception, ArgumentError
    nil
  end

  def changes(row)
    return note_changes(row) if row.item_type == "MemberNote"

    allowed = VALUES.fetch(row.item_type, [])
    fields = row.changeset.to_h.except("id", "created_at", "updated_at", "lock_version")
    references.context(row, fields) + fields.filter_map do |field, values|
      next if values.all?(&:nil?)
      if references.supported?(row, field)
        next [ field.humanize, values.map { |id| references.label(row, field, id) } ]
      end

      label = row.item_type == "User" && row.event == "update" ? account_change(field, values) : field.humanize
      [ label, (values if allowed.include?(field)) ]
    end
  rescue Psych::Exception, ArgumentError
    []
  end

  private
    def references
      @references ||= AuditReferences.new(@history, rows)
    end

    def note_changes(row)
      note = visible_note(row)
      return [ [ "Restricted note details", nil ] ] unless note

      recipient = note.person.display_name || note.event.students.find_by(person_id: note.person_id)&.display_name ||
        note.event.attendees.find_by(person_id: note.person_id)&.name || "Member unavailable"
      classes = Array(row.changeset["classification"]).compact.presence || [ note.classification ]
      [
        [ "Event", [ note.event.name ] ],
        [ "Note for", [ recipient ] ],
        [ "Author", [ note.author.person&.staff_name || "User #{note.author_id.first(8)}" ] ],
        [ "Classification", classes.map { |key| MemberNote::CLASSIFICATIONS.fetch(key) } ]
      ]
    end

    def account_change(field, values)
      before, after = values
      case field
      when "sign_in_count"
        after.to_i > before.to_i ? "Successful sign-in · total" : "Sign-in count"
      when "current_sign_in_at" then "Latest sign-in"
      when "last_sign_in_at" then "Previous sign-in"
      when "failed_attempts"
        return "Failed sign-in counter reset" if after == 0
        return "Failed sign-in attempts increased" if after.to_i > before.to_i

        "Failed sign-in attempts"
      when "remember_created_at"
        return "Remember me cleared" unless after

        before ? "Remember me refreshed" : "Remember me enabled"
      when "locked_at" then after ? "Account locked" : "Account unlocked"
      when "otp_required_for_login" then after ? "MFA enabled" : "MFA disabled"
      when "password_changed_at" then "Password changed"
      else field.humanize
      end
    end

    def utc_date(value)
      date = Date.iso8601(value)
      Time.utc(date.year, date.month, date.day)
    end

    def filter(scope, filters)
      scope = scope.where(item_type: filters[:kind]) if filters[:kind].present?
      scope = scope.where(event: filters[:operation]) if filters[:operation].present?
      scope = scope.where(whodunnit: filters[:actor]) if filters[:actor].present?
      scope = scope.where(item_id: filters[:record_id].strip) if filters[:record_id].present?
      scope = scope.where(created_at: utc_date(filters[:from])..) if filters[:from].present?
      scope = scope.where(created_at: ...utc_date(filters[:through]).next_day) if filters[:through].present?
      scope
    rescue Date::Error
      @error = "Enter valid dates."
      scope.none
    end

    def order(sort)
      recent = { created_at: :desc, id: :desc }
      case sort
      when "oldest" then { created_at: :asc, id: :asc }
      when "type" then { item_type: :asc, **recent }
      when "action" then { event: :asc, **recent }
      else recent
      end
    end
end
