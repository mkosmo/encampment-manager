class Student < ApplicationRecord
  include EventOrganizationMembership
  has_paper_trail skip: %i[registration_data]
  encrypts :registration_data
  self.filter_attributes += %i[first_name last_name registration_data]

  belongs_to :person
  belongs_to :event
  validates :registration_id, :registration_status, :first_name, :last_name, presence: true
  SHIRT_SIZES = %w[XS S M L XL 2XL 3XL 4XL].freeze
  SHIRT_ALIASES = { "XXL" => "2XL", "XXXL" => "3XL", "XXXXL" => "4XL" }.freeze

  normalizes :shirt_size, :shirt_size_override, with: ->(value) { value.strip.upcase.presence }
  validates :shirt_size_override, inclusion: { in: SHIRT_SIZES }, allow_nil: true, if: :will_save_change_to_shirt_size_override?
  validates :shirt_size, inclusion: { in: SHIRT_SIZES }, allow_nil: true, if: :will_save_change_to_shirt_size?
  validate :assignable_organization

  def eligible?
    slotted != false
  end

  def registration_fields
    JSON.parse(registration_data)
  end

  def self.standard_shirt_size(value)
    size = value.to_s.strip.upcase
    SHIRT_SIZES.include?(size) ? size : SHIRT_ALIASES[size]
  end

  def effective_shirt_size
    return Student.standard_shirt_size(shirt_size_override) if shirt_size_override.present?

    Student.standard_shirt_size(shirt_size) unless event.shirt_sizes_locked?
  end

  def display_name
    person.display_name || [ grade, first_name, last_name ].compact.join(" ")
  end

  def home_unit
    member = person.capwatch_member
    return unit unless member&.unit.present?

    [ member.region, member.wing, member.unit ].compact_blank.join("-")
  end

  private
    def assignable_organization
      return unless event_organization

      errors.add(:event_organization, "requires a slotted student") unless eligible?
      unless event_organization.student_assignable?
        errors.add(:event_organization, "does not accept students")
      end
    end
end
