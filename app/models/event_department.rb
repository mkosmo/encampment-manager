class EventDepartment < ApplicationRecord
  has_paper_trail
  belongs_to :event
  normalizes :name, with: ->(value) { value.strip }
  validates :name, presence: true, uniqueness: { scope: :event_id, case_sensitive: false }

  def self.resolve(event, name)
    event.event_departments.where("lower(name) = lower(?)", name.strip).first || event.event_departments.create!(name: name)
  end
end
