class User < ApplicationRecord
  belongs_to :person, optional: true
  has_many :federation_mappings, through: :person
  validates :person_id, uniqueness: true, allow_nil: true
  validates :person, presence: true, if: -> { person_id.present? }

  devise :two_factor_authenticatable, :recoverable, :rememberable, :validatable,
         :confirmable, :lockable, :timeoutable, :trackable

  include TwoFactorSecurity

  # Don't send delayed account-help mail after a password or address change.
  generates_token_for :account_help, expires_in: 15.minutes do
    Digest::SHA256.hexdigest([ email, unconfirmed_email, authenticatable_salt ].to_json)
  end

  # The password step expires on credential changes or a completed sign-in.
  generates_token_for :login_challenge, expires_in: 5.minutes do
    [ Digest::SHA256.hexdigest(authenticatable_salt), sign_in_count, person_id ]
  end

  validates :account_state, inclusion: { in: %w[enabled disabled archived] }
  # Record the change without putting password hashes in PaperTrail.
  validate :replace_temporary_password, on: :update, if: :will_save_change_to_encrypted_password?
  before_update :record_password_change, if: :will_save_change_to_encrypted_password?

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
    temporary_password_expires_at.nil? && account_state == "enabled" && super && capwatch_access?
  end

  def temporary_password_usable?
    temporary_password_expires_at&.future? && account_state == "enabled" && confirmed? &&
      !access_locked? && !otp_required_for_login? && capwatch_access?
  end

  def inactive_message
    return :inactive unless account_state == "enabled"

    capwatch_access? ? super : :membership_unavailable
  end

  def change_password(current_password:, code:, password:, confirmation:)
    with_lock do
      unless password.is_a?(String) && password.present? && self.class.password_length.cover?(password.length)
        errors.add(:base, "Enter a new password between #{self.class.password_length.min} and #{self.class.password_length.max} characters.")
        next false
      end
      unless password == confirmation
        errors.add(:base, "New passwords do not match.")
        next false
      end
      unless verify_security_credentials(current_password, code)
        errors.add(:base, otp_required_for_login? ? "Check your current password and verification code." : "Check your current password.")
        next false
      end

      self.remember_created_at = nil
      reset_password(password, confirmation)
    end
  end

  # Only call after verifying the provider's ID token.
  def self.find_by_federation(issuer:, subject:)
    return unless issuer.is_a?(String) && subject.is_a?(String)

    user = FederationMapping.find_by(issuer: issuer, subject: subject)&.person&.user
    user if user&.active_for_authentication?
  end

  private
    def replace_temporary_password
      if temporary_password_expires_at_in_database && Devise::Encryptor.compare(self.class, encrypted_password_in_database, password)
        errors.add(:password, "must differ from the temporary password")
      end
    end

    def record_password_change
      self.temporary_password_expires_at = nil
      self.password_changed_at = Time.current
    end

    def capwatch_access?
      return true if person_id.nil?

      person.present? && (person.capid.nil? || person.on_roster?)
    end
end
