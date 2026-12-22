class StaffContact < ApplicationRecord
  has_paper_trail
  belongs_to :event
  belongs_to :person

  normalizes :email, :cell_phone, with: ->(value) { value.strip.presence }
  validates :email, length: { maximum: 254 }, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_nil: true
  validates :cell_phone, format: { with: /\A\+?[0-9 ().-]{7,32}\z/ }, allow_nil: true
  validate :phone_length

  private
    def phone_length
      if cell_phone && !(7..15).cover?(cell_phone.count("0-9"))
        errors.add(:cell_phone, "must have 7 to 15 digits")
      end
    end
end
