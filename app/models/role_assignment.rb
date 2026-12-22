class RoleAssignment < ApplicationRecord
  SCOPED_ROLES = %w[admin viewer].freeze
  ROLES = (SCOPED_ROLES + %w[sysop]).freeze
  SCOPES = %w[global organization event].freeze

  has_paper_trail meta: { audit_orgid: :orgid }

  belongs_to :person
  belongs_to :organization, class_name: "CAPWATCH::Organization", foreign_key: :orgid,
    primary_key: :orgid, optional: true
  belongs_to :event, optional: true

  validates :role, inclusion: { in: ROLES }, uniqueness: { scope: %i[person_id orgid event_id] }
  validates :scope_type, inclusion: { in: SCOPES }
  validates :scope_type, inclusion: { in: %w[global], message: "must be global for Sysop" }, if: -> { role == "sysop" }
  validates :organization, presence: true, if: -> { scope_type == "organization" }
  validates :event, presence: true, if: -> { scope_type == "event" }
  validates :orgid, absence: true, unless: -> { scope_type == "organization" }
  validates :event_id, absence: true, unless: -> { scope_type == "event" }

  # Revoke and re-grant instead of moving a grant to a different target.
  attr_readonly :person_id, :role, :scope_type, :orgid, :event_id
end
