class MemberNote < ApplicationRecord
  CLASSIFICATIONS = {
    "general" => "General", "senior" => "Senior Restricted",
    "health_services" => "Health Services Restricted", "privileged" => "Privileged"
  }.freeze

  belongs_to :event
  belongs_to :person
  belongs_to :author, class_name: "User"
  belongs_to :edited_by, class_name: "User", optional: true
  encrypts :note_text
  self.filter_attributes += [ :note_text ]
  has_paper_trail skip: [ :note_text ]
  validates :classification, inclusion: { in: CLASSIFICATIONS.keys }
  validates :note_text, presence: true, length: { maximum: 4000 }
end
