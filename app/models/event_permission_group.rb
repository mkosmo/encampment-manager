class EventPermissionGroup < ApplicationRecord
  has_paper_trail
  belongs_to :event
  has_many :memberships, class_name: "EventPermissionGroupMembership", dependent: :destroy
  has_many :people, through: :memberships
  before_destroy { grants.each(&:destroy!) }

  normalizes :name, :description, with: ->(value) { value.strip.presence }
  validates :name, presence: true, length: { maximum: 100 }, uniqueness: { scope: :event_id, case_sensitive: false }
  validates :description, length: { maximum: 500 }

  def recipient
    "group:#{id}"
  end

  def grants
    event.event_permission_grants.where(recipient: recipient)
  end
end
