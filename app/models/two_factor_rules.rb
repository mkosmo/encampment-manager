class TwoFactorRules
  KEY = "authentication.two_factor.required"
  LEVELS = %w[global region wing group unit event].freeze
  OPTIONS = LEVELS.product(RoleAssignment::SCOPED_ROLES).map { |level, role| "#{level}:#{role}" }.freeze
  DEFAULTS = LEVELS.map { |level| "#{level}:admin" }.freeze

  def self.required
    JSON.parse(Setting.fetch(KEY, DEFAULTS.to_json))
  end

  def self.update!(selections)
    raise ArgumentError unless selections.is_a?(Array) && (selections - OPTIONS).empty?

    Setting.put(KEY, selections.uniq.to_json)
  end

  def self.required_for?(person)
    return false unless person

    rules = required
    person.role_assignments.includes(:organization).any? do |grant|
      next true if grant.role == "sysop"

      level = grant.scope_type
      if level == "organization"
        level = grant.organization&.scope&.downcase
        # Missing or unfamiliar CAPWATCH levels cannot weaken an organization rule.
        unless %w[region wing group unit].include?(level)
          next %w[region wing group unit].any? { |scope| rules.include?("#{scope}:#{grant.role}") }
        end
      end
      rules.include?("#{level}:#{grant.role}")
    end
  end
end
