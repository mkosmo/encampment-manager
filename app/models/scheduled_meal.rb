class ScheduledMeal < ApplicationRecord
  include MealDetails
  has_paper_trail
  belongs_to :event
  belongs_to :user
  belongs_to :meal, optional: true
  validates :starts_at, :ends_at, presence: true
  validates :ends_at, comparison: { greater_than: :starts_at }, if: -> { starts_at && ends_at }

  validate on: :planning do
    errors.add(:ends_at, "must be in the future") if ends_at && ends_at <= Time.current
  end

  scope :due, ->(now) {
    where(meal_id: nil, starts_at: ..now)
      .where("ends_at > ?", now)
      .or(where.not(meal_id: nil).where(finished_at: nil, ends_at: ..now))
  }

  def set_window(date, start_time, end_time)
    day = Date.iso8601(date.to_s)
    zone = Time.find_zone!(event.meal_time_zone)
    self.starts_at = local_time(zone, day, start_time)
    last_day = end_time.to_s < start_time.to_s ? day.next_day : day
    self.ends_at = local_time(zone, last_day, end_time)
  rescue Date::Error
    self.starts_at = self.ends_at = nil
  end

  def window
    from = starts_at.in_time_zone(event.meal_time_zone)
    to = ends_at.in_time_zone(event.meal_time_zone)
    "#{from.strftime("%d %b %Y %H:%M")} – #{to.strftime(from.to_date == to.to_date ? "%H:%M %Z" : "%d %b %Y %H:%M %Z")}"
  end

  # All transitions take place under the same event lock as the door counters.
  def open!(operator)
    return meal if meal_id?

    opened = Meal.open_for!(event, operator, attributes.slice("name", "location", "guests"))
    update!(meal: opened, finished_at: (Time.current if ends_at <= Time.current))
    opened
  end

  def advance!
    event.with_lock do
      reload
      now = Time.current
      if meal_id?
        return if finished_at? || now < ends_at

        meal.update!(closed_at: now) unless meal.closed_at?
        update!(finished_at: now)
      elsif !event.accountability_closed? && starts_at <= now && now < ends_at
        open!(user)
      end
    end
  end

  private
    def local_time(zone, day, value)
      return unless value.to_s.match?(/\A(?:[01]\d|2[0-3]):[0-5]\d\z/)

      time = zone.local(day.year, day.month, day.day, *value.split(":").map(&:to_i))
      time if time.strftime("%H:%M") == value
    end
end
