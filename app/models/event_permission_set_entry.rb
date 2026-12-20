class EventPermissionSetEntry < ApplicationRecord
  has_paper_trail
  belongs_to :event_permission_set
  validates :capability, inclusion: { in: EventPermissionGrant::SET_CAPABILITIES.keys },
    uniqueness: { scope: :event_permission_set_id }
end
