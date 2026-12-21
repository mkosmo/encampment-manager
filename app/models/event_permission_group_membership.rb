class EventPermissionGroupMembership < ApplicationRecord
  has_paper_trail
  belongs_to :event_permission_group
  belongs_to :person
  validates :person_id, uniqueness: { scope: :event_permission_group_id }
  validate :eligible_staff

  private
    def eligible_staff
      event = event_permission_group&.event
      return unless event && person_id
      return if event.activity_director_id == person_id || event.staff_assignments.exists?(person_id: person_id, access_approved: true)

      errors.add(:person, "must have approved staff access at this event")
    end
end
