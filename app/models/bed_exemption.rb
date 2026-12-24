class BedExemption < ApplicationRecord
  has_paper_trail
  belongs_to :event
  belongs_to :person

  validates :person_id, uniqueness: { scope: :event_id }
  validate :unassigned_member

  private
    def unassigned_member
      return unless event && person_id

      unless DormBed.eligible_ids(event).include?(person_id) && !event.dorm_beds.exists?(person_id: person_id)
        errors.add(:person, "must be an unassigned staff member or eligible student")
      end
    end
end
