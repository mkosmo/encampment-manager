class RoomKey < ApplicationRecord
  has_paper_trail
  belongs_to :event
  belongs_to :dorm_room
  has_many :loans, class_name: "RoomKeyLoan", dependent: :restrict_with_error
  has_many :losses, class_name: "RoomKeyLoss", dependent: :restrict_with_error
  has_one :current_loss, -> { where(found_at: nil) }, class_name: "RoomKeyLoss"
  has_one :current_loan, -> { outstanding }, class_name: "RoomKeyLoan"

  normalizes :tag, with: ->(value) { value.strip.presence }
  validates :tag, length: { maximum: 60 }, uniqueness: { scope: :event_id, case_sensitive: false }, allow_nil: true
  validates :number, numericality: { only_integer: true, greater_than: 0 }
  validate do
    errors.add(:dorm_room, "must belong to this event") unless dorm_room&.dorm_building&.event_id == event_id
  end

  def label
    [ "#{dorm_room.dorm_building.name}/#{dorm_room.name} ##{number}", tag ].compact.join(" · ")
  end
end
