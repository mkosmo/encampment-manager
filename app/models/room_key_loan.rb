class RoomKeyLoan < ApplicationRecord
  has_paper_trail
  belongs_to :event
  belongs_to :room_key
  belongs_to :person
  belongs_to :user
  belongs_to :returned_by, class_name: "User", optional: true

  # Tie an acknowledgment to the current loans, including reissues of the same key.
  def self.outstanding_revision
    loans = where(returned_at: nil).order(:id).pluck(:id)
    Digest::SHA256.hexdigest(loans.join(",")) if loans.any?
  end

  validate do
    errors.add(:room_key, "must belong to this event") unless room_key&.event_id == event_id
    errors.add(:returned_by, "must match return status") if returned_at.present? != returned_by_id.present?
  end
end
