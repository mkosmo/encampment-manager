class DormRoom < ApplicationRecord
  has_paper_trail
  belongs_to :dorm_building
  has_many :room_keys, dependent: :restrict_with_error
  has_many :dorm_beds, -> { order(:number) }, dependent: :destroy
  before_destroy :require_empty, prepend: true

  STATUSES = { "available" => "Available", "spare" => "Spare", "unavailable" => "Unavailable",
    "maintenance" => "Maintenance", "special_use" => "Special use" }.freeze
  normalizes :name, :suite, with: ->(value) { value.strip.presence }
  validates :name, presence: true, length: { maximum: 40 }, uniqueness: { scope: :dorm_building_id, case_sensitive: false }
  validates :suite, length: { maximum: 40 }
  validates :status, inclusion: { in: STATUSES.keys }

  def configure!(attributes, count)
    capacity = Integer(count.to_s, 10, exception: false)
    raise ArgumentError, "Enter a bed count between 1 and 500." unless capacity&.between?(1, 500)

    transaction do
      update!(attributes)
      surplus = dorm_beds.where("number > ?", capacity)
      raise ArgumentError, "Move occupants out of the beds being removed first." if surplus.where.not(person_id: nil).exists?

      surplus.each(&:destroy!)
      ((dorm_beds.maximum(:number).to_i + 1)..capacity).each do |number|
        dorm_beds.create!(event: dorm_building.event, number: number)
      end
    end
  end

  private
    def require_empty
      return unless dorm_beds.where.not(person_id: nil).exists?

      errors.add(:base, "Move occupants out before removing this room.")
      throw :abort
    end
end
