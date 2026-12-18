class User < ApplicationRecord
  belongs_to :person, optional: true
  has_many :federation_mappings, through: :person
  validates :person_id, uniqueness: true, allow_nil: true
  validates :person, presence: true, if: -> { person_id.present? }

  devise :two_factor_authenticatable, :recoverable, :rememberable, :validatable,
         :confirmable, :lockable, :timeoutable, :trackable

  include TwoFactorSecurity

  has_paper_trail skip: %i[
    encrypted_password reset_password_token confirmation_token unlock_token otp_secret otp_backup_codes consumed_timestep
  ]

  # Keep Devise's email parameter and limit CAPID lookup to password sign-in.
  def self.find_for_database_authentication(conditions)
    identifier = conditions[:email]
    return unless identifier.is_a?(String)

    identifier = identifier.strip
    return super unless identifier.match?(/\A[0-9]+\z/)

    where(conditions.except(:email)).find_by(person_id: Person.where(capid: identifier).select(:id))
  end

  # Devise runs this for new sign-ins and when restoring a session.
  def active_for_authentication?
    super && capwatch_access?
  end

  def inactive_message
    capwatch_access? ? super : :membership_unavailable
  end

  # Only call after verifying the provider's ID token.
  def self.find_by_federation(issuer:, subject:)
    return unless issuer.is_a?(String) && subject.is_a?(String)

    user = FederationMapping.find_by(issuer: issuer, subject: subject)&.person&.user
    user if user&.active_for_authentication?
  end

  private
    def capwatch_access?
      return true if person_id.nil?

      person.present? && (person.capid.nil? || person.on_roster?)
    end
end
