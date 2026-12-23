class TrainingReview
  Result = Data.define(:label, :minutes, :gaps, :conflicts, :by_code, :estimates) do
    def issues? = gaps.any? || conflicts.any?
  end

  attr_reader :mode, :sessions, :results, :paths, :days, :edition

  def initialize(event, published: false)
    @edition = event.training_edition
    @mode = published ? event.published_training_mode : event.training_mode
    @paths = mode == "organization" ? event.event_organizations.paths : {}
    @units = event.event_organizations.index_by(&:id)
    @sessions = event.training_sessions.where(published: published).includes(:event_organization).order(:starts_at, :ends_at, :id).to_a
    @days = if event.start_date && event.end_date
      (event.start_date..event.end_date).to_a
    else
      sessions.map { |s| s.starts_at.to_date }.uniq
    end
    groups = paths.select { |id, _| @units.fetch(id).student_assignable? }
    groups = { nil => "All students" } if groups.empty?
    # Many flights share the entire program. Evaluate each distinct schedule once per review.
    schedules = {}
    @results = groups.to_h do |id, label|
      rows = for_unit(id)
      result = schedules[rows] ||= evaluate(label, rows)
      [ id, result.with(label: label) ]
    end
  end

  def revision
    Digest::SHA256.hexdigest([ edition.id, mode, days, paths, results.keys, sessions.map { |s| [ s.id, s.lock_version ] } ].to_json)
  end

  def issues? = results.values.any?(&:issues?)

  def parent_id(id) = @units.fetch(id).parent_id

  def for_unit(id)
    ids = [ nil ]
    while id && !ids.include?(id)
      ids << id
      id = parent_id(id)
    end
    sessions.select { |s| ids.include?(s.event_organization_id) }
  end

  def copy_to(source, target)
    fields = %w[code additional_codes title location uniform instructor starts_at ends_at credit_minutes]
    existing = for_unit(target.id).map { |row| row.attributes.slice(*fields) }.to_set
    sessions.count do |row|
      next false unless !row.published? && row.event_organization_id == source.id
      next false unless existing.add?(row.attributes.slice(*fields))

      copy = row.dup
      copy.event_organization = target
      copy.save!
    end
  end

  def copy_day(source, target)
    fields = %w[event_organization_id code additional_codes title location uniform instructor starts_at ends_at credit_minutes]
    existing = sessions.select { |row| row.starts_at.to_date == target }.map { |row| row.attributes.slice(*fields) }.to_set
    sessions.count do |row|
      next false if row.published? || row.starts_at.to_date != source

      copy = row.dup
      copy.set_times(target.iso8601, row.starts_at.strftime("%H:%M"), row.ends_at.strftime("%H:%M"))
      next false unless existing.add?(copy.attributes.slice(*fields))

      copy.save!
    end
  end

  def credit(session)
    return 0 if session.staff_activity? || session.contact_blocks.empty?

    session.credit_minutes || session.duration
  end

  private
    # Squadron staff, department heads and training officers meet independently.
    # General staff activities (including sleep) occupy every staff track.
    def tracks(row)
      return [ :students ] unless row.staff_activity?

      meetings = %w[X14 X15 X16]
      (row.codes & meetings).presence || meetings
    end

    # Only time-specific routines have an implied start when missing. Use the
    # group's usual local start, falling back to these times for sparse drafts.
    ROUTINE_STARTS = {
      "X5" => "06:00", "X6" => "06:15", "L2A" => "06:45", "X9" => "07:00",
      "X10" => "12:00", "L2B" => "17:30", "X11" => "18:00", "X8" => "20:30",
      "X7" => "21:00", "X12" => "21:30"
    }.freeze

    def student_window(rows)
      students = rows.reject(&:staff_activity?).select { |row| days.include?(row.starts_at.to_date) }
      arrival = students.find { |row| row.codes.include?("X1") }&.starts_at
      dismissal = students.reverse.find { |row| row.codes.include?("X19") }&.starts_at
      return [ nil, nil, {} ] if arrival && dismissal && dismissal <= arrival

      starts = {}
      students.each do |row|
        row.codes.each { |key| starts[[ key, row.starts_at.to_date ]] ||= row.starts_at.strftime("%H:%M") }
      end
      [ arrival, dismissal, starts ]
    end

    def outside_window?(date, code, arrival, dismissal, starts)
      return true if arrival && date < arrival.to_date
      return true if dismissal && date > dismissal.to_date
      return false unless date == arrival&.to_date || date == dismissal&.to_date
      return false unless ROUTINE_STARTS.key?(code)
      return false if starts.key?([ code, date ])
      return true if code == "X12" && date == dismissal&.to_date

      times = days.filter_map { |day| starts[[ code, day ]] }.sort
      clock = times[times.size / 2] || ROUTINE_STARTS.fetch(code)
      (date == arrival&.to_date && clock < arrival.strftime("%H:%M")) ||
        (date == dismissal&.to_date && clock >= dismissal.strftime("%H:%M"))
    end

    def evaluate(label, rows)
      minutes = Hash.new(0)
      by_code = Hash.new(0)
      daily = Hash.new(0)
      gaps = []
      estimates = []
      conflicts = Set.new
      # Staff-only activities may run in parallel with the student program.
      audiences = Hash.new { |hash, key| hash[key] = [] }
      rows.each { |row| tracks(row).each { |key| audiences[key] << row } }
      audiences.each_value do |track|
        latest = nil
        track.each do |row|
          conflicts.merge([ latest, row ]) if latest && latest.ends_at > row.starts_at
          latest = row if !latest || latest.ends_at < row.ends_at
        end
      end
      rows.each do |row|
        next if conflicts.include?(row)
        unless days.include?(row.starts_at.to_date)
          gaps << "#{row.codes.join("/")} · #{row.starts_at.to_date} outside event dates" if credit(row).positive?
          next
        end

        credited = credit(row)
        minutes[row.contact_blocks.first] += credited if credited.positive?
        minutes["total"] += credited
        row.codes.each do |key|
          lesson = edition.catalog.fetch(key)
          next if row.staff_activity? && !lesson["rule"].start_with?("staff")

          amount = lesson["block"] == "X" || row.staff_activity? ? row.duration - credited : credited
          by_code[key] += amount
          daily[[ key, row.starts_at.to_date ]] += amount
        end
      end
      arrival, dismissal, starts = student_window(rows)
      edition.catalog.each do |code, lesson|
        rule = lesson["rule"]
        target = lesson["minutes"].to_i
        if %w[daily minimum staff_minimum].include?(rule)
          days.each do |date|
            next if rule != "staff_minimum" && outside_window?(date, code, arrival, dismissal, starts)

            actual = daily[[ code, date ]]
            if actual < (rule == "daily" ? 1 : target)
              gaps << "#{date.strftime('%d %b')} · #{code} #{lesson['title']} · #{actual} of #{target} min"
            elsif rule == "daily" && actual < target
              estimates << "#{date.strftime('%d %b')} · #{code} · #{actual} of ~#{target} min"
            end
          end
        elsif %w[once staff].include?(rule) && by_code[code].zero?
          gaps << "#{code} · #{lesson['title']}"
        elsif by_code[code].positive? && by_code[code] < target
          estimates << "#{code} · #{by_code[code]} of ~#{target} min"
        end
      end
      honor = rows.find { |s| s.codes.include?("C1") }
      flights = rows.find { |s| s.codes.include?("L1A") }
      if edition.name == TrainingEdition::BASELINE && honor && flights && honor.ends_at > flights.starts_at
        gaps << "C1 · Complete the honor agreement before release to flights."
      end
      edition.minimums.each do |block, minimum|
        missing = minimum.to_i - minutes[block]
        gaps << "#{TrainingEdition::BLOCKS.fetch(block, 'Total')} · #{missing} min short" if missing.positive?
      end
      Result.new(label, minutes, gaps, conflicts, by_code, estimates)
    end
end
