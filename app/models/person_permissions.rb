# One person's direct grants. Group grants and permissions implied by other
# actions never become editable assignments here.
class PersonPermissions
  Grant = EventPermissionGrant
  attr_reader :sections, :revision, :recipient

  def initialize(event, person_id)
    staff = event.staff_assignments.exists?(person_id: person_id)
    raise ActiveRecord::RecordNotFound unless staff || event.activity_director_id == person_id

    @recipient = "person:#{person_id}"
    @grants = event.event_permission_grants.where(recipient: recipient)
    @current = @grants.to_a.index_by do |grant|
      "#{grant.coverage}:#{grant.capability || "set:#{grant.event_permission_set_id}"}"
    end
    @choices = {}
    @sections = {}
    sets = event.event_permission_sets.includes(:entries).order(:name)
    sets.each do |set|
      add("Permission sets", "set:#{set.id}", set.name, set.capabilities, staff)
    end
    Grant::SECTIONS.each do |section, keys|
      keys.each do |key|
        add(section, key, Grant::CAPABILITIES.fetch(key), [ key ], staff || Grant::EXPLICIT.include?(key))
      end
    end
    snapshot = [ event.id, person_id, @current.keys.sort, @choices.keys.sort, sets.map { |set| [ set.id, set.capabilities.sort ] } ]
    @revision = Digest::SHA256.hexdigest(snapshot.to_json)
  end

  def checked?(value)
    @current.key?(value)
  end

  # Called under the event lock, with the same authorization as bulk changes.
  def save!(values, expected_revision)
    raise ArgumentError, "Permissions changed. Review the current assignments and try again." unless revision == expected_revision
    raise ArgumentError, "Incomplete permission form." unless values.include?("none")

    selected = values.uniq - [ "none" ]
    raise ArgumentError, "Invalid permission or coverage." unless (selected - @choices.keys).empty?

    (@current.keys - selected).each { |key| @current.fetch(key).destroy! }
    (selected - @current.keys).each { |key| @grants.create!(@choices.fetch(key)) }
  end

  private
    def add(section, key, label, capabilities, allowed)
      options = {}
      Grant::SCOPES.each_key do |scope|
        value = "#{scope}:#{key}"
        next unless checked?(value) || (allowed && (scope == "event" || (capabilities & Grant::EVENT_ONLY).empty?))

        options[scope] = value
        attrs = key.start_with?("set:") ? { event_permission_set_id: key.delete_prefix("set:") } : { capability: key }
        @choices[value] = attrs.merge(coverage: scope, recipient: recipient)
      end
      (@sections[section] ||= {})[key] = [ label, options, capabilities ] if options.any?
    end
end
