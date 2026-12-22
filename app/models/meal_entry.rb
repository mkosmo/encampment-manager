class MealEntry < ApplicationRecord
  has_paper_trail
  belongs_to :meal
  belongs_to :user
  belongs_to :attendee, optional: true
  scope :counted, -> { where(voided_at: nil) }
  validates :quantity, numericality: { only_integer: true, in: 1..9999 }
  validate do
    errors.add(:attendee, "must belong to this event") if attendee && attendee.event_id != meal.event_id
  end
end
