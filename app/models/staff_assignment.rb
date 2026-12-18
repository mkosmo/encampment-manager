class StaffAssignment < ApplicationRecord
  include EventOrganizationMembership
  has_paper_trail

  belongs_to :event
  belongs_to :person, optional: true
  belongs_to :manager, class_name: "StaffAssignment", optional: true, inverse_of: :direct_reports
  has_many :direct_reports, class_name: "StaffAssignment", foreign_key: :manager_id,
    inverse_of: :manager, dependent: :restrict_with_error

  normalizes :title, :department, with: ->(value) { value.strip.presence }
  validates :person, presence: { message: "must be a CAPWATCH member or a local person" }
  validate :valid_reporting_line

  def effective_department
    department || manager&.effective_department
  end

  private
    def valid_reporting_line
      return unless event

      errors.add(:event, "needs an activity director") unless event.activity_director_id
      return unless manager_id

      parents = event.staff_assignments.pluck(:id, :manager_id).to_h
      seen = Set.new([ id ])
      cursor = manager_id
      while cursor
        return errors.add(:manager, "must belong to this event") unless parents.key?(cursor)
        return errors.add(:manager, "would create a reporting loop") unless seen.add?(cursor)

        cursor = parents[cursor]
      end
    end
end
