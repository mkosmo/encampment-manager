class EventPermissionGrant < ApplicationRecord
  has_paper_trail
  belongs_to :event
  belongs_to :event_permission_set, optional: true

  REPORTS = {
    "meal_headcounts" => "View meal headcount report",
    "flight_rosters" => "View flight rosters",
    "dormitory_rosters" => "View dormitory rosters",
    "lost_keys" => "View lost room key report",
    "door_cards" => "View door cards",
    "shirt_order" => "View T-shirt order report",
    "shirt_distribution" => "View T-shirt distribution report"
  }.freeze
  CAPABILITIES = {
    **REPORTS,
    "manage_safety" => "Manage safety settings and refresh weather",
    "audit_log" => "View event audit log",
    "manage_training" => "Edit and publish the master training schedule",
    "command_dashboard" => "View command dashboard and command post display",
    "count_meals" => "Count meals and log meal locations",
    "manage_meals" => "Configure, schedule, open, close, reopen and count meals",
    "privileged_rooms" => "Access privileged rooms (individuals only)",
    "housing" => "Manage housing and bed assignments",
    "lock_shirt_sizes" => "Lock and correct student T-shirt sizes",
    "view_unit_rosters" => "View unit rosters (My Flight / My Squadron)",
    "dashboard" => "View accountability dashboard", "details" => "View attendee details",
    "relocate" => "Update locations", "confirm" => "Confirm attendance",
    "checks" => "Start and close checks", "delete_checks" => "Delete checks",
    "export" => "Export accountability reports", "drop_off" => "Record drop-offs",
    "sign_in" => "Sign in attendees", "late" => "Manage expected late", "no_show" => "Mark no-shows",
    "override_sign_in" => "Override sign-in or approve one exception (individuals only)",
    "print" => "Print checklists and tags", "windows" => "Manage arrival windows and in-processing",
    "leave" => "Temporary sign-out", "return" => "Return from trip", "sign_out" => "Final sign-out",
    "member_notes" => "View and add member notes",
    "edit_notes" => "Edit notes",
    "health_services" => "Health Services Restricted notes",
    "privileged_notes" => "Privileged notes (individuals only)",
    "equipment_directory" => "Logistics · Full person directory (individuals only)",
    "equipment" => "View equipment", "issue" => "Issue equipment", "receive" => "Receive equipment"
  }.freeze
  SECTIONS = {
    "Command" => %w[manage_safety audit_log command_dashboard manage_training],
    "Accountability" => %w[view_unit_rosters dashboard details relocate confirm checks delete_checks export],
    "In-processing" => %w[windows drop_off sign_in override_sign_in late no_show print],
    "Trips and sign-out" => %w[leave return sign_out],
    "Meals" => %w[count_meals manage_meals],
    "Housing" => %w[housing privileged_rooms],
    "Reports" => REPORTS.keys,
    "Logistics" => %w[equipment issue receive equipment_directory],
    "T-shirts" => %w[lock_shirt_sizes],
    "Member notes" => %w[member_notes edit_notes health_services privileged_notes]
  }.freeze
  INDIVIDUAL_ONLY = %w[equipment_directory privileged_notes privileged_rooms override_sign_in].freeze
  EXPLICIT = (INDIVIDUAL_ONLY + %w[health_services view_unit_rosters member_notes edit_notes]).freeze
  SET_CAPABILITIES = CAPABILITIES.except(*INDIVIDUAL_ONLY).freeze
  EQUIPMENT = %w[equipment issue receive].freeze
  EVENT_ONLY = (INDIVIDUAL_ONLY + %w[manage_safety audit_log manage_training command_dashboard count_meals manage_meals meal_headcounts lost_keys housing windows checks delete_checks lock_shirt_sizes]).freeze
  GROUPS = { "staff" => "All staff", "senior" => "Senior staff", "cadre" => "Cadet cadre" }.freeze
  SCOPES = { "event" => "Entire event", "unit" => "Assigned organizations only",
    "tree" => "Assigned organizations and descendants" }.freeze

  validates :recipient, presence: true, uniqueness: { scope: %i[event_id coverage capability event_permission_set_id] }
  validates :coverage, inclusion: { in: SCOPES.keys }
  validates :capability, inclusion: { in: CAPABILITIES.keys }, allow_nil: true
  validate :valid_assignment

  def capabilities
    event_permission_set ? event_permission_set.capabilities : [ capability ]
  end

  def label
    event_permission_set&.name || CAPABILITIES.fetch(capability)
  end

  private
    def valid_assignment
      unless event && (capability.present? ^ event_permission_set_id.present?) &&
          (!event_permission_set_id || event_permission_set&.event_id == event_id)
        errors.add(:base, "Choose one permission or set from this event.")
        return
      end
      if coverage != "event" && (capabilities & EVENT_ONLY).any?
        errors.add(:coverage, "must be Entire event for this permission.")
      end
      return if EXPLICIT.include?(capability) && recipient == "person:#{event.activity_director_id}"

      if INDIVIDUAL_ONLY.include?(capability) && !recipient.to_s.start_with?("person:")
        errors.add(:recipient, "must be an individual for this permission.")
        return
      end
      return if GROUPS.key?(recipient)

      kind, id = recipient.to_s.split(":", 2)
      valid = case kind
      when "group" then event.event_permission_groups.exists?(id: id)
      when "person" then event.staff_assignments.exists?(person_id: id)
      when "department" then event.event_departments.exists?(id: id)
      when "organization" then event.event_organizations.exists?(id: id)
      when "branch" then event.staff_assignments.exists?(id: id)
      end
      errors.add(:recipient, "must belong to this event") unless id.present? && valid
    end
end
