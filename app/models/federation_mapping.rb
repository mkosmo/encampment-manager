class FederationMapping < ApplicationRecord
  GOOGLE_ISSUER = "https://accounts.google.com".freeze

  has_paper_trail
  self.filter_attributes += [ :subject ]
  belongs_to :person

  # Google accepts both spellings. Keep all other OIDC identifiers exact.
  normalizes :issuer, with: ->(value) { value == "accounts.google.com" ? GOOGLE_ISSUER : value }
  validates :issuer, :subject, presence: true
  validates :subject, uniqueness: { scope: :issuer }, length: { maximum: 255 }

  # Changing an identity or its owner requires an explicit unlink and relink.
  attr_readonly :issuer, :subject, :person_id
end
