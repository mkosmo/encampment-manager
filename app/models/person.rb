class Person < ApplicationRecord
  has_paper_trail
  self.filter_attributes += %i[ capid local_name ]

  has_many :role_assignments, dependent: :restrict_with_error
  has_one :user, dependent: :restrict_with_error
  has_many :federation_mappings, dependent: :restrict_with_error
  belongs_to :capwatch_member, class_name: "CAPWATCH::Member", primary_key: :capid,
    foreign_key: :capid, optional: true, inverse_of: :person

  normalizes :capid, :local_name, with: ->(value) { value.strip.presence }
  validates :capid, uniqueness: true, format: { with: /\A[0-9]+\z/ }, allow_nil: true
  validates :local_name, presence: true, if: -> { capid.nil? }

  delegate :name_first, :name_last, :rank, :wing, :unit, :organization, :expiration,
    to: :capwatch_member, allow_nil: true
  has_many :contacts, through: :capwatch_member
  has_many :duty_positions, through: :capwatch_member

  # Check the current roster even when this instance cached an older member.
  def on_roster?
    capid.present? && CAPWATCH::Member.exists?(capid: capid)
  end

  def full_name
    capwatch_member&.full_name.presence || local_name
  end
end
