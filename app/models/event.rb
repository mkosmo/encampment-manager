class Event < ApplicationRecord
  has_paper_trail

  belongs_to :organization, class_name: "CAPWATCH::Organization", foreign_key: :orgid, primary_key: :orgid
  has_many :role_assignments, dependent: :restrict_with_error

  validates :name, presence: true
  validates :organization, presence: true
end
