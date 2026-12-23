class TrainingCalendar
  def initialize(review)
    @review = review
  end

  def snapshot
    conflicts = @review.results.values.flat_map { |result| result.conflicts.map(&:id) }.to_set
    {
      sessions: @review.sessions.map { |row| session_data(row).merge(conflict: conflicts.include?(row.id)) },
      totals: @review.results.values.map { |result| { label: result.label, minutes: result.minutes["total"], gaps: result.gaps.size } },
      mode: @review.mode, revision: @review.revision
    }
  end

  def published_snapshot
    { sessions: @review.sessions.select(&:published?).map do |row|
      session_data(row).except("lock_version", "credit_minutes").merge(contact: @review.credit(row))
    end }
  end

  private
    # Use the event's wall clock throughout, even for editors in other zones.
    def session_data(row)
      row.attributes.slice("id", "lock_version", "title", "location", "uniform", "instructor", "credit_minutes",
        "event_organization_id").merge(
          codes: row.codes, date: row.starts_at.to_date.iso8601, start_time: row.starts_at.strftime("%H:%M"),
          end_time: row.ends_at.strftime("%H:%M"), staff: row.staff_activity?, block: row.contact_blocks.first
        )
    end
end
