class DormBed < ApplicationRecord
  has_paper_trail
  belongs_to :event
  belongs_to :dorm_room
  belongs_to :person, optional: true

  validates :number, numericality: { only_integer: true, greater_than: 0 }
  validates :person_id, uniqueness: { scope: :event_id }, allow_nil: true
  validate :same_event
  validate :eligible_occupant, if: -> { person_id.present? && will_save_change_to_person_id? }

  def open?
    person_id.nil? && dorm_room.status == "available"
  end

  def spare?
    person_id.nil? && dorm_room.status == "spare"
  end

  def self.eligible_ids(event)
    [ event.activity_director_id, *event.staff_assignments.pluck(:person_id),
      *event.students.where(slotted: [ true, nil ]).pluck(:person_id) ].compact.uniq
  end

  def self.occupant_names(event, ids, include_capid: true)
    occupant_details(event, ids).transform_values do |person, name|
      [ name, (person.capid if include_capid) ].compact.join(" · ")
    end
  end

  def self.occupant_details(event, ids)
    students = event.students.where(person_id: ids).select(:person_id, :grade, :first_name, :last_name).index_by(&:person_id)
    Person.where(id: ids).includes(:capwatch_member).to_h do |person|
      student = students[person.id]
      name = person.display_name || (student && [ student.grade, student.first_name, student.last_name ].compact.join(" "))
      [ person.id, [ person, name || "Member unavailable" ] ]
    end
  end

  private
    def same_event
      errors.add(:dorm_room, "must belong to this event") unless dorm_room&.dorm_building&.event_id == event_id
    end

    def eligible_occupant
      errors.add(:person, "is marked as not needing a bed") if event.bed_exemptions.exists?(person_id: person_id)
      errors.add(:person, "must be on the staff or eligible student roster") unless self.class.eligible_ids(event).include?(person_id)
    end
end
