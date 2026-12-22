class ApparelExclusion < ApplicationRecord
  has_paper_trail
  belongs_to :event
  belongs_to :person
  validates :item_key, presence: true

  def self.by_person
    pluck(:person_id, :item_key).group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
  end
end
