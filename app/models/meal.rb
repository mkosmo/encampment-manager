class Meal < ApplicationRecord
  has_paper_trail
  belongs_to :event
  belongs_to :user
  has_one :scheduled_meal, dependent: :restrict_with_error
  has_many :entries, class_name: "MealEntry", dependent: :restrict_with_error
  include MealDetails

  def self.open_for!(event, operator, attributes)
    raise CountError, "Accountability is closed." if event.accountability_closed?

    event.meals.create!(attributes.merge(user: operator, on_site: event.attendees.where(status: "present").count))
  end

  class CountError < StandardError; end

  def expected
    on_site + guests
  end

  def self.totals
    MealEntry.counted.where(meal_id: select(:id)).group(:meal_id).sum(:quantity)
  end

  # The event lock serializes all entrances with sign-outs and meal closure.
  def record!(operator, token, fields)
    raise CountError, "Meal closed." if closed_at?
    raise CountError, "Reload this page before counting." unless token.to_s.match?(/\A[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\z/i)
    return "Already recorded." if entries.exists?(request_id: token)

    if fields.key?(:scan_code)
      code = fields[:scan_code].to_s.strip
      raise CountError, "Enter a numeric CAPID." unless code.match?(/\A[0-9]+\z/)

      attendee = event.attendees.joins(:person).find_by(people: { capid: code })
      raise CountError, "CAPID not on this event roster." unless attendee
      raise CountError, "Already counted for this meal." if entries.exists?(attendee: attendee)
      raise CountError, "Attendee must be signed in and on site." unless attendee.status == "present"

      Accountability::Operations.new(event, operator).move!(attendee, movement: "relocate", location: location, meal_name: name)
      entries.create!(user: operator, attendee: attendee, quantity: 1, request_id: token)
      yield attendee if block_given?
      "Counted #{attendee.name}."
    else
      quantity = Integer(fields[:quantity].to_s, 10, exception: false)
      raise CountError, "Enter a count from 1 to 9,999." unless quantity&.between?(1, 9999)

      entries.create!(user: operator, quantity: quantity, request_id: token)
      "Added #{quantity} without CAPID."
    end
  end

  def undo!(operator, entry_id)
    raise CountError, "Meal closed." if closed_at?

    entry = entries.counted.find_by(id: entry_id, user: operator, attendee_id: nil)
    raise CountError, "That count is no longer available." unless entry

    entry.update!(voided_at: Time.current)
    "Removed #{entry.quantity} from the count."
  end
end
