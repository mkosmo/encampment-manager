class Reports::NotesSummary
  attr_reader :classes, :pagy, :notes, :error, :members, :filters

  def initialize(event, policy, filters)
    @event = event
    @filters = filters
    allowed = Hash.new { |hash, key| hash[key] = [] }
    policy.note_member_ids.each do |id|
      policy.note_classifications(id).each { |key| allowed[key] << id }
    end
    @classes = MemberNote::CLASSIFICATIONS.slice(*allowed.keys)
    @scope = allowed.reduce(event.member_notes.none) do |scope, (key, ids)|
      scope.or(event.member_notes.where(classification: key, person_id: ids))
    end
  end

  def privileged?
    @privileged ||= @scope.exists?(classification: "privileged")
  end

  def load_page(redact:)
    scope = @scope
    scope = scope.where(classification: filters[:classification]) if filters[:classification].present?
    if redact && filters.values_at(:note_text, :author_search).any?(&:present?)
      scope = scope.where.not(classification: "privileged")
    end
    first = parse_time(:from)
    last = parse_time(:until)
    @error = "End time must be at or after the start time." if first && last && first > last
    scope = scope.none if error
    scope = scope.where(created_at: first..) if first
    scope = scope.where(created_at: ...(last + 1.minute)) if last

    if filters[:person_search].present?
      people = member_labels(scope.distinct.pluck(:person_id))
      scope = scope.where(person_id: people.select { |_, label| matches?(label, :person_search) }.keys)
    end
    if filters[:author_search].present?
      authors = User.where(id: scope.select(:author_id)).includes(person: :capwatch_member)
      ids = authors.filter_map { |author| author.id if matches?(author.person&.staff_name || "Operator", :author_search) }
      scope = scope.where(author_id: ids)
    end
    # Note bodies are encrypted. Only decrypt authorized, unredacted candidates in bounded batches.
    if filters[:note_text].present?
      ids = []
      scope.select(:id, :note_text).find_each(batch_size: 100) do |note|
        ids << note.id if matches?(note.note_text, :note_text)
      end
      scope = scope.where(id: ids)
    end
    direction = filters[:order] == "oldest" ? :asc : :desc
    count = scope.count
    limit = filters[:limit].to_i.presence_in([ 25, 50, 100 ]) || 25
    page = filters[:page].to_i.clamp(1, [ 1, count.ceildiv(limit) ].max)
    @pagy = Pagy::Offset.new(count: count, limit: limit, page: page)
    @notes = scope.order(created_at: direction, id: direction).offset(pagy.offset).limit(limit)
      .includes(author: { person: :capwatch_member }, edited_by: { person: :capwatch_member }).to_a
    @members = member_labels(notes.map(&:person_id))
  end

  private
    def parse_time(key)
      return if filters[key].blank?

      DateTime.strptime(filters[key], "%Y-%m-%dT%H:%M").to_time.utc
    rescue Date::Error
      @error = "Enter a valid date and time."
      nil
    end

    def matches?(text, key)
      value = text.downcase
      filters[key].downcase.split.all? { |word| value.include?(word) }
    end

    def member_labels(ids)
      students = @event.students.where(person_id: ids).pluck(:person_id, :grade, :first_name, :last_name)
        .to_h { |id, *name| [ id, name.compact_blank.join(" ").presence ] }
      attendees = @event.attendees.where(person_id: ids).pluck(:person_id, :name).to_h
      Person.where(id: ids).includes(:capwatch_member).to_h do |person|
        name = person.display_name || students[person.id] || attendees[person.id] || "Member unavailable"
        [ person.id, [ name, person.capid ].compact.join(" · ") ]
      end
    end
end
