class ArrivalWindow < ApplicationRecord
  has_paper_trail
  belongs_to :event
  has_many :attendees, dependent: :restrict_with_error

  normalizes :name, with: ->(name) { name.strip.presence }
  validates :name, presence: true, length: { maximum: 100 }, uniqueness: { scope: :event_id, case_sensitive: false }

  scope :open_now, -> { where.not(opened_at: nil).where(closed_at: nil) }

  def open?
    opened_at.present? && closed_at.nil?
  end
end
