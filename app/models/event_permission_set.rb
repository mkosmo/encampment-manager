class EventPermissionSet < ApplicationRecord
  has_paper_trail
  belongs_to :event
  has_many :entries, class_name: "EventPermissionSetEntry", dependent: :destroy
  has_many :grants, class_name: "EventPermissionGrant", dependent: :restrict_with_error
  normalizes :name, with: ->(value) { value.strip }
  validates :name, presence: true, length: { maximum: 100 }, uniqueness: { scope: :event_id, case_sensitive: false }

  def self.install_defaults!(event)
    {
      "Accountability Scanner" => [ "staff", %w[dashboard details confirm relocate late] ],
      "In-Processing Operator" => [ "Administration", %w[drop_off sign_in late print] ],
      "Logistics Operator" => [ "Logistics", %w[equipment issue receive] ]
    }.each do |name, (target, capabilities)|
      recipient = target == "staff" ? target : "department:#{EventDepartment.resolve(event, target).id}"
      set = event.event_permission_sets.new
      set.configure!(name, capabilities)
      event.event_permission_grants.create!(recipient: recipient, event_permission_set: set, coverage: "event")
    end
  end

  def capabilities
    entries.map(&:capability)
  end

  def configure!(label, permissions)
    raise ArgumentError, "Choose at least one permission." if permissions.empty?
    if (permissions & EventPermissionGrant::EVENT_ONLY).any? && persisted? && grants.where.not(coverage: "event").exists?
      raise ArgumentError, "Remove scoped assignments before adding event-wide permissions."
    end

    transaction do
      update!(name: label)
      entries.to_a.each { |entry| entry.destroy! unless permissions.include?(entry.capability) }
      (permissions - entries.reload.map(&:capability)).uniq.each { |key| entries.create!(capability: key) }
    end
  end
end
