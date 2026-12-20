class AccountHelp
  # Production uses shared Solid Cache. The normal Rails test cache is a null store.
  STORE = Rails.env.test? ? ActiveSupport::Cache::MemoryStore.new : Rails.cache

  def self.request(kind, email)
    address = email.strip.downcase
    user = User.find_by(unconfirmed_email: address) if kind == :confirmation
    user ||= User.find_by(email: address)
    return unless user

    # Serialize the first counter write too, when there's no cache row to lock yet.
    user.with_lock do
      next unless user.email == address || (kind == :confirmation && user.unconfirmed_email == address)
      next if kind == :unlock && !user.access_locked?
      next if kind == :confirmation && user.confirmed? && !user.pending_reconfirmation?

      key = "account-help:#{user.id}"
      next unless STORE.increment("#{key}:#{kind}", 1, expires_in: 1.minute) == 1
      next unless STORE.increment("#{key}:hour", 1, expires_in: 1.hour)&.between?(1, 3)

      AccountHelpJob.perform_later(kind.to_s, user.generate_token_for(:account_help))
    end
  end
end
