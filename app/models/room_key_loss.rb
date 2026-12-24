class RoomKeyLoss < ApplicationRecord
  has_paper_trail
  belongs_to :event
  belongs_to :room_key
  belongs_to :room_key_loan, optional: true
  belongs_to :user
  belongs_to :found_by, class_name: "User", optional: true

  # Called under the same event lock as checkout and check-in.
  def self.report!(key, loan_id, user)
    loan = key.current_loan
    if key.current_loss || loan&.id != loan_id.presence
      raise ArgumentError, "Key status changed. Review the current holder before reporting a loss."
    end

    loss = key.losses.create!(event: key.event, room_key_loan: loan, user: user, key_label: key.label)
    loan&.update!(lost_at: loss.created_at)
    loss
  end

  def recover!(destination, operator)
    raise ArgumentError, "This loss has already been resolved." if found_at
    unless destination == "inventory" || (destination == "holder" && room_key_loan)
      raise ArgumentError, "Choose a valid recovery destination."
    end

    update!(destination: destination, found_at: Time.current, found_by: operator)
    if destination == "holder"
      room_key.loans.create!(event: event, user: operator, person: room_key_loan.person)
    end
  end
end
