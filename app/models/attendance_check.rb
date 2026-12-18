class AttendanceCheck < ApplicationRecord
  has_paper_trail
  belongs_to :event
  belongs_to :user
  has_many :entries, class_name: "AttendanceEntry", dependent: :destroy
  normalizes :name, with: ->(v) { v.strip.presence }
  validates :name, presence: true, length: { maximum: 120 }
end
