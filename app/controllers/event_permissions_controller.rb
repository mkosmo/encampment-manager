class EventPermissionsController < ApplicationController
  before_action :load_event
  rescue_from ActiveRecord::RecordInvalid, ActiveRecord::RecordNotDestroyed, ArgumentError, with: :invalid_change

  def index
    skip_policy_scope # All recipients and assignments are from the authorized event.
    @tab = params[:tab].presence_in(%w[sets effective person groups]) || "assignments"
    @sets = @event.event_permission_sets.includes(:entries).order(:name)
    if @tab == "sets"
      @copyable = EventPermissionSet.where(event_id: managed_events.select(:id)).where.not(event_id: @event.id)
        .includes(:event).order(:name)
      return
    end

    @groups = @event.event_permission_groups.order(:name)
    if @tab == "groups"
      load_groups
      return
    end

    load_targets
    if @tab.in?(%w[effective person])
      if params[:person_id].present?
        inspect_access
        @editor = PersonPermissions.new(@event, @person.id) if @tab == "person"
      end
      return
    end

    load_options
    grants = @event.event_permission_grants.includes(event_permission_set: :entries).to_a
    terms = params[:permission_search].to_s.downcase.split.first(10)
    grants.select! do |grant|
      text = [ @targets[grant.recipient], grant.label, EventPermissionGrant::SCOPES[grant.coverage],
        *grant.capabilities.map { |key| EventPermissionGrant::CAPABILITIES[key] } ].join(" ").downcase
      terms.all? { |term| text.include?(term) }
    end
    grants.sort_by! { |grant| [ @targets[grant.recipient].to_s.downcase, grant.label, grant.id ] }
    @pagy = Pagy::Offset.new(count: grants.size, limit: 25, page: [ 1, params[:page].to_s.to_i ].max)
    @pagy = Pagy::Offset.new(count: grants.size, limit: 25, page: @pagy.last) unless @pagy.in_range?
    @grants = grants.slice(@pagy.offset, @pagy.limit) || []
    @pending = @rows.reject { |row| row.position.access_approved? }
  end

  def create
    change("Permissions assigned.", tab: ("groups" if params[:group_id])) do
      recipients = params[:group_id] ? [ selected_group.recipient ] : selected(:recipients)
      attrs = grant_attributes
      recipients.each { |recipient| @event.event_permission_grants.create!(attrs.merge(recipient: recipient)) }
    end
  end

  def update
    change("Assignment updated.") do
      @event.event_permission_grants.find(params[:id]).update!(grant_attributes)
    end
  end

  def revoke
    change("Assignments revoked.", tab: ("groups" if params[:group_id])) do
      grants = params[:group_id] ? selected_group.grants : @event.event_permission_grants
      grants.find(selected(:grant_ids)).each(&:destroy!)
    end
  end

  def approve
    change("Staff access approved.") do
      @event.staff_assignments.where(access_approved: false).find(selected(:positions)).each { |row| row.update!(access_approved: true) }
    end
  end

  def save_person
    @person_id = params.expect(:person_id)
    change("Direct permissions saved.", tab: "person") do
      editor = PersonPermissions.new(@event, @person_id)
      editor.save!(params.expect(choices: []), params.expect(:revision))
    end
  end

  def save_group
    change("Group saved.", tab: "groups") do
      group = params[:group_id] ? selected_group : @event.event_permission_groups.new
      group.update!(params.permit(:name, :description))
      @group_id = group.id
    end
  end

  def change_members
    change("Group membership updated.", tab: "groups") do
      group = selected_group
      ids = params.permit(people: []).fetch(:people, []).compact_blank.uniq
      raise ArgumentError, "Select at least one person." if ids.empty?

      case params[:operation]
      when "add"
        ids.each { |id| group.memberships.create!(person_id: id) }
      when "remove"
        members = group.memberships.where(person_id: ids).to_a
        raise ArgumentError, "Membership changed. Review the group and try again." unless members.size == ids.size

        members.each(&:destroy!)
      else
        raise ArgumentError, "Choose a membership action."
      end
    end
  end

  def remove_group
    change("Group deleted.", tab: "groups") do
      selected_group.destroy!
      @group_id = nil
    end
  end

  def save_set
    change("Permission set saved.", tab: "sets") do
      set = params[:set_id].present? ? @event.event_permission_sets.find(params[:set_id]) : @event.event_permission_sets.new
      set.configure!(params.expect(:name), selected(:capabilities))
    end
  end

  def copy_set
    change("Permission set copied without assignments.", tab: "sets") do
      source = EventPermissionSet.where(event_id: managed_events.select(:id)).find(params.expect(:source_id))
      @event.event_permission_sets.new.configure!(params.expect(:name), source.capabilities)
    end
  end

  def remove_set
    change("Permission set removed.", tab: "sets") do
      @event.event_permission_sets.find(params.expect(:set_id)).destroy!
    end
  end

  private
    def load_event
      response.headers["Cache-Control"] = "no-store"
      @event = authorize Event.friendly.find(params[:event_id]), :manage_permissions?
    end

    def change(message, tab: nil)
      @change_tab = tab
      @event.with_lock do
        raise Pundit::NotAuthorizedError unless EventPolicy.new(current_user, @event).manage_permissions?

        yield
      end
      redirect_to event_permissions_path(@event, tab: tab, person_id: @person_id, group_id: @group_id), notice: message, status: :see_other
    end

    def invalid_change(error)
      message = error.is_a?(ArgumentError) ? error.message : error.record.errors.full_messages.to_sentence
      redirect_to event_permissions_path(@event, tab: @change_tab, person_id: @person_id, group_id: @group_id), alert: message, status: :see_other
    end

    def selected(key)
      values = params.permit(key => []).fetch(key, []).compact_blank.uniq
      raise ArgumentError, "Choose between 1 and 100 items." unless values.size.between?(1, 100)

      values
    end

    def grant_attributes
      choice = params.expect(:permission)
      set = @event.event_permission_sets.find(choice.delete_prefix("set:")) if choice.start_with?("set:")
      { event_permission_set: set, capability: (choice unless set), coverage: params.expect(:coverage) }
    end

    def managed_events
      events = RoleAccess.new(current_user).events(:admin)
      current_user.person_id ? events.or(Event.where(activity_director_id: current_user.person_id)) : events
    end

    def selected_group
      group = @event.event_permission_groups.find(params.expect(:group_id))
      @group_id = group.id
      group
    end

    def load_options
      @options = { "Permission sets" => @sets.map { |set| [ set.name, "set:#{set.id}" ] } }
      EventPermissionGrant::SECTIONS.each do |section, keys|
        keys = keys - EventPermissionGrant::INDIVIDUAL_ONLY if @group
        @options[section] = keys.map { |key| [ EventPermissionGrant::CAPABILITIES.fetch(key), key ] }
      end
    end

    def load_groups
      unless params[:group_id]
        @member_counts = @event.event_permission_group_memberships.group(:event_permission_group_id).count
        @grant_counts = @event.event_permission_grants.group(:recipient).count
        return
      end

      @group = selected_group
      @grants = @group.grants.includes(:event_permission_set).sort_by(&:label)
      load_options
      @positions = StaffHierarchy.new(@event).rows.select { |row| row.position.access_approved? }.group_by { |row| row.position.person_id }
      @members = @group.people.includes(:capwatch_member).sort_by(&:staff_name)
      eligible = [ @event.activity_director, *@positions.values.map { |rows| rows.first.position.person } ].compact.uniq
      @candidates = (eligible - @members).sort_by(&:staff_name)
    end

    def load_targets
      @targets = EventPermissionGrant::GROUPS.dup
      @groups.each { |group| @targets[group.recipient] = "Group · #{group.name}" }
      @event.event_departments.order(:name).each { |d| @targets["department:#{d.id}"] = "Department · #{d.name}" }
      @paths = @event.event_organizations.paths
      @paths.each { |id, name| @targets["organization:#{id}"] = "Organization · #{name}" }
      @rows = StaffHierarchy.new(@event).rows
      @rows.each { |row| @targets["branch:#{row.position.id}"] = "Branch · #{row.label} · #{row.position.id.first(8)}" }
      @people = [ @event.activity_director, *@rows.map { |row| row.position.person } ].compact.uniq.sort_by(&:staff_name)
      @people.each do |person|
        @targets["person:#{person.id}"] = "Person · #{person.staff_name} · #{person.capid || person.id.first(8)}"
      end
      unless @rows.any? { |r| r.position.person_id == @event.activity_director_id }
        @targets["person:#{@event.activity_director_id}"] += " (directory and restricted note grants only)" if @event.activity_director
      end
    end

    def inspect_access
      @person = @people.find { |person| person.id == params[:person_id] }
      raise ActiveRecord::RecordNotFound unless @person

      user = @person.user
      @login = if !user
        "No login. Showing assigned permissions only."
      elsif !user.active_for_authentication?
        "Account inactive. Access is blocked."
      elsif user.needs_two_factor_setup?
        "Two-factor enrollment required before access."
      end
      @authority = if @person.id == @event.activity_director_id
        "Activity director"
      elsif EventPolicy.new(user, @event).update?
        "Administrator"
      end
      @access = EventAccess.new(@event, @person, full: @authority.present?)
    end
end
