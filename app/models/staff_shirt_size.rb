class StaffShirtSize < ApplicationRecord
  has_paper_trail
  belongs_to :event
  belongs_to :person
  validates :size, inclusion: { in: Student::SHIRT_SIZES }
end
