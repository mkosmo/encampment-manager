class EquipmentIssue < ApplicationRecord
  has_paper_trail
  belongs_to :event
  belongs_to :person
  belongs_to :user
  belongs_to :returned_by, class_name: "User", optional: true
  normalizes :item, with: ->(v) { v.strip.presence }
  validates :item, presence: true, length: { maximum: 150 }
  validates :quantity, numericality: { only_integer: true, in: 1..9999 }

  def outstanding?
    returnable? && !returned_at
  end
end
