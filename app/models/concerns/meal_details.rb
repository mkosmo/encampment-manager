module MealDetails
  extend ActiveSupport::Concern

  included do
    normalizes :name, :location, with: ->(value) { value.strip.presence }
    validates :name, :location, presence: true, length: { maximum: 100 }
    validates :guests, numericality: { only_integer: true, in: 0..9999 }
  end
end
