module EventOrganizationMembership
  extend ActiveSupport::Concern

  included do
    belongs_to :event_organization, optional: true
    validate :organization_in_event, if: :event_organization_id?
  end

  private
    def organization_in_event
      unless event_organization && event_organization.event_id == event_id
        errors.add(:event_organization, "must belong to this event")
      end
    end
end
