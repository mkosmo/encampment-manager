class Setting < ApplicationRecord
  self.filter_attributes += [ :value ]
  encrypts :value
  validates :key, :value, presence: true
  validates :secret, inclusion: { in: [ true ] }, if: -> { %w[capwatch.username capwatch.password].include?(key) }

  def self.put(key, value, secret: false)
    # All values are encrypted. Only the boolean visibility flag is stored in plaintext.
    raise ArgumentError, "secret must be a boolean" unless [ true, false ].include?(secret)

    setting = find_or_initialize_by(key: key)
    setting.update!(value: value.to_s, secret: secret.equal?(true))
    setting
  end

  def self.fetch(key, default = nil)
    find_by(key: key)&.value || default
  end

  def serializable_hash(options = nil)
    secret? ? super.except("value") : super
  end
end
