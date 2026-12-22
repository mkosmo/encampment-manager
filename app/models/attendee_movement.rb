class AttendeeMovement < ApplicationRecord
  has_paper_trail
  LABELS = {
    "location_scan" => "Location scan",
    "drop_off" => "Record drop-off", "shuttle" => "Shuttle departure", "relocate" => "Update location",
    "sign_in" => "Sign in", "leave" => "Temporary sign-out", "return" => "Return from trip",
    "sign_out" => "Final sign-out", "no_show" => "Mark no-show", "attendance" => "Check in"
  }.freeze
  belongs_to :attendee
  belongs_to :user
  self.filter_attributes += %i[location responsible_party]
  normalizes :location, :responsible_party, with: ->(v) { v.strip.presence }
  validates :location, presence: true, length: { maximum: 150 }
  validates :responsible_party, length: { maximum: 150 }, presence: true, if: -> { %w[leave sign_out shuttle].include?(action) }
  validates :return_due_at, presence: true, if: -> { action == "leave" }
end
