class ScheduledMealBatch
  Result = Data.define(:created, :skipped)

  def initialize(template)
    @template = template
  end

  # The controller holds the event lock and transaction across the whole batch.
  def save(first_date, last_date, start_time, end_time)
    first = Date.iso8601(first_date.to_s)
    last = Date.iso8601(last_date.to_s)
    return invalid("Last date cannot be before the first date.") if last < first
    return invalid("Schedule at most 366 days at once.") if last - first >= 366

    event = @template.event
    existing = event.scheduled_meals.where(name: @template.name, location: @template.location).pluck(:starts_at).to_set
    planned = []
    skipped = 0
    first.upto(last) do |day|
      schedule = @template.dup
      schedule.event = event
      schedule.set_window(day.iso8601, start_time, end_time)
      if existing.include?(schedule.starts_at)
        skipped += 1
        next
      end
      unless schedule.valid?(:planning)
        return invalid("#{day.to_fs(:long)} · #{schedule.errors.full_messages.to_sentence}")
      end
      planned << schedule
    end
    planned.each(&:save!)
    Result.new(planned.length, skipped)
  rescue Date::Error
    invalid("Enter a valid first and last date.")
  end

  private
    def invalid(message)
      @template.errors.add(:base, message)
      nil
    end
end
