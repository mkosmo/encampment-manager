class RoomKeyLoan < ApplicationRecord
  has_paper_trail
  belongs_to :event
  belongs_to :room_key
  belongs_to :person
  belongs_to :user
  belongs_to :returned_by, class_name: "User", optional: true

  scope :outstanding, -> { where(returned_at: nil, lost_at: nil) }
  validate do
    errors.add(:room_key, "is lost") if new_record? && room_key&.losses&.exists?(found_at: nil)
    errors.add(:returned_at, "cannot be set for a lost key") if lost_at && returned_at
  end

  # Tie an acknowledgment to the current loans, including reissues of the same key.
  def self.outstanding_revision
    loans = outstanding.order(:id).pluck(:id)
    Digest::SHA256.hexdigest(loans.join(",")) if loans.any?
  end

  validate do
    errors.add(:room_key, "must belong to this event") unless room_key&.event_id == event_id
    errors.add(:returned_by, "must match return status") if returned_at.present? != returned_by_id.present?
  end
end
