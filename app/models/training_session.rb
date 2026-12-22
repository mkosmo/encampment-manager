class TrainingSession < ApplicationRecord
  has_paper_trail
  belongs_to :event
  belongs_to :event_organization, optional: true
  validates :title, :code, :starts_at, :ends_at, presence: true
  validates :title, :location, :uniform, :instructor, length: { maximum: 160 }
  validates :credit_minutes, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validate :check_session

  def codes
    [ code, *additional_codes ].compact_blank
  end

  def codes=(values)
    self.code, *self.additional_codes = Array(values).compact_blank.uniq
  end

  def staff_activity?
    codes.any? { |key| event.training_edition.catalog.fetch(key)["rule"].start_with?("staff") }
  end

  def contact_blocks
    codes.map { |key| event.training_edition.catalog.fetch(key)["block"] }.uniq - [ "X" ]
  end

  def duration
    ((ends_at - starts_at) / 60).to_i
  end

  def set_times(day, first, last)
    date = Date.iso8601(day)
    self.starts_at = local_time(date, first)
    self.ends_at = local_time(last < first ? date.next_day : date, last)
  rescue Date::Error
    self.starts_at = self.ends_at = nil
  end

  private
    def local_time(date, clock)
      return unless clock.match?(/\A([01]\d|2[0-3]):[0-5]\d\z/)

      value = Time.zone.local(date.year, date.month, date.day, *clock.split(":").map(&:to_i))
      value if value.strftime("%H:%M") == clock
    end

    def check_session
      catalog = event&.training_edition&.catalog || {}
      unless codes.all? { |key| catalog.key?(key) }
        errors.add(:codes, "must belong to the event edition")
        return
      end
      if contact_blocks.many?
        errors.add(:codes, "must share a contact block. Split different subjects into separate sessions.")
      end
      if staff_activity? && codes.any? { |key| catalog.fetch(key)["block"] != "X" && !catalog.fetch(key)["rule"].start_with?("staff") }
        errors.add(:codes, "cannot combine student instruction with a staff activity")
      end
      if !staff_activity? && contact_blocks.any? && codes.any? { |key| catalog.fetch(key)["block"] == "X" } && credit_minutes.nil?
        errors.add(:credit_minutes, "must be specified when combining instruction and administrative time")
      end
      if event_organization_id && event&.training_mode == "all"
        errors.add(:event_organization, "cannot be selected in all-students mode")
      end
      if event_organization_id && event_organization&.event_id != event_id
        errors.add(:event_organization, "must be part of this event")
      end
      return unless starts_at && ends_at

      errors.add(:ends_at, "must be after start") unless duration.positive?
      errors.add(:credit_minutes, "cannot exceed the session") if credit_minutes.to_i > duration
      if (contact_blocks.empty? || staff_activity?) && credit_minutes.to_i.positive?
        errors.add(:credit_minutes, "must be zero for non-contact sessions")
      end
    end
end
