module TwoFactorSecurity
  extend ActiveSupport::Concern

  # Use the gem's backup code hashing without a second Warden login strategy.
  include Devise::Models::TwoFactorBackupable

  included do
    self.filter_attributes += %i[otp_secret otp_backup_codes]
  end

  def two_factor_required?
    TwoFactorRules.required_for?(person)
  end

  def needs_two_factor_setup?
    !otp_required_for_login? && two_factor_required?
  end

  def serializable_hash(options = nil)
    super.except("otp_secret", "otp_backup_codes", "otp_attempt")
  end

  # Invalidate other sessions whenever a factor changes.
  def authenticatable_salt
    return super if otp_session_version.to_i.zero?

    "#{super}:#{otp_session_version}"
  end

  # Serialize consumption so two concurrent requests cannot reuse a code.
  def validate_and_consume_otp!(code, options = {})
    return false unless code.is_a?(String)

    code = code.strip
    with_lock do
      next false unless otp_required_for_login?

      case code
      when /\A[0-9]{6}\z/ then super(code, options)
      when /\A[0-9a-f]{32}\z/ then invalidate_otp_backup_code!(code)
      else false
      end
    end
  end

  def verify_security_credentials(password, code)
    valid_for_authentication? do
      password.is_a?(String) && valid_password?(password) &&
        (!otp_required_for_login? || validate_and_consume_otp!(code))
    end
  end

  def enroll_two_factor(secret:, code:, password:, current_code:)
    return unless secret.present? && code.is_a?(String) && code.match?(/\A[0-9]{6}\z/)

    with_lock do
      authenticator = otp(secret)
      timestamp = authenticator.verify(code, drift_behind: self.class.otp_allowed_drift,
        drift_ahead: self.class.otp_allowed_drift)
      next unless timestamp && verify_security_credentials(password, current_code)

      codes = generate_otp_backup_codes!
      update!(otp_secret: secret, otp_required_for_login: true, consumed_timestep: timestamp / authenticator.interval,
        otp_session_version: otp_session_version + 1, remember_created_at: nil)
      codes
    end
  end

  def disable_two_factor(password:, code:)
    with_lock do
      next false unless otp_required_for_login? && !two_factor_required? && verify_security_credentials(password, code)

      update!(otp_secret: nil, otp_required_for_login: false, otp_backup_codes: [], consumed_timestep: nil,
        otp_session_version: otp_session_version + 1, remember_created_at: nil)
    end
  end
end
