class Person < ApplicationRecord
  has_paper_trail
  self.filter_attributes += %i[ capid local_name local_unit ]

  belongs_to :local_created_by, class_name: "User", optional: true
  has_many :directed_events, class_name: "Event", foreign_key: :activity_director_id, dependent: :restrict_with_error
  has_many :bed_exemptions, dependent: :restrict_with_error
  has_many :room_key_loans, dependent: :restrict_with_error
  has_many :equipment_issues, dependent: :restrict_with_error
  has_many :attendees, dependent: :restrict_with_error
  has_many :students, dependent: :restrict_with_error
  has_many :staff_assignments, dependent: :restrict_with_error
  has_many :role_assignments, dependent: :restrict_with_error
  has_one :profile_contact, dependent: :destroy
  has_one :account_invitation, dependent: :restrict_with_error
  has_one :user, dependent: :restrict_with_error
  has_many :federation_mappings, dependent: :restrict_with_error
  belongs_to :capwatch_member, class_name: "CAPWATCH::Member", primary_key: :capid,
    foreign_key: :capid, optional: true, inverse_of: :person

  normalizes :capid, :local_name, :local_rank, :local_unit, with: ->(value) { value.strip.presence }
  validates :capid, uniqueness: true, format: { with: /\A[0-9]+\z/ }, allow_nil: true
  # A CAPWATCH import can retire the local name while retaining the original creator.
  validates :local_name, presence: true, if: -> { capid.nil? || validation_context == :local_profile }
  validates :local_name, :local_rank, :local_unit, length: { maximum: 150 }

  delegate :name_first, :name_last, :wing, :unit, :organization, :expiration,
    to: :capwatch_member, allow_nil: true
  has_many :contacts, through: :capwatch_member
  has_many :duty_positions, through: :capwatch_member

  # Check the current roster even when this instance cached an older member.
  def on_roster?
    capid.present? && CAPWATCH::Member.exists?(capid: capid)
  end

  def self.search_for_event(event, query)
    scope = all
    query.first(150).split.first(10).each do |term|
      pattern = "%#{Person.sanitize_sql_like(term)}%"
      members = CAPWATCH::Member.where("name_first ILIKE ? OR name_last ILIKE ?", pattern, pattern)
      students = event.students.where("first_name ILIKE ? OR last_name ILIKE ?", pattern, pattern)
      matches = Person.where("people.capid ILIKE ? OR people.local_name ILIKE ? OR people.id::text = ?", pattern, pattern, term)
        .or(Person.where(capid: members.select(:capid))).or(Person.where(id: students.select(:person_id)))
      scope = scope.and(matches)
    end
    scope.order(:capid, :local_name, :id)
  end

  def self.for_staff(identifier)
    value = identifier.to_s.strip
    if value.match?(/\A[0-9]+\z/)
      person = find_or_initialize_by(capid: value)
      person if person.local_name.present? || person.on_roster?
    elsif value.match?(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/)
      find_by(id: value, capid: nil)
    end
  end

  def rank
    capwatch_member ? capwatch_member.rank : local_rank
  end

  def staff_identifier
    capid || id
  end

  def display_name
    name = full_name&.strip.presence
    [ rank&.strip.presence, name ].compact.join(" ") if name
  end

  def staff_sort_key
    first, _, last = local_name.to_s.rpartition(" ")
    [
      (name_last.presence || last).strip.downcase,
      (name_first.presence || first).strip.downcase,
      rank.to_s.strip.downcase,
      capid.to_i
    ]
  end

  def staff_name
    display_name || "Member unavailable"
  end

  def full_name
    capwatch_member&.full_name.presence || local_name
  end
end
