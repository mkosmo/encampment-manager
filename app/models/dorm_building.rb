class DormBuilding < ApplicationRecord
  has_paper_trail
  belongs_to :event
  has_many :dorm_rooms, dependent: :restrict_with_error

  normalizes :name, with: ->(value) { value.strip }
  validates :name, presence: true, length: { maximum: 60 }, uniqueness: { scope: :event_id, case_sensitive: false }
end
