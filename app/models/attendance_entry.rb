class AttendanceEntry < ApplicationRecord
  has_paper_trail
  belongs_to :attendance_check
  belongs_to :attendee
  belongs_to :user, optional: true
  validates :status, inclusion: { in: %w[pending confirmed away departed absent] }
end
