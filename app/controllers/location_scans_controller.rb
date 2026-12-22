class LocationScansController < AccountabilityBaseController
  GROUPS = { "senior" => "Senior staff", "cadre" => "Cadet cadre", "student" => "Students" }.freeze

  def show
    Time.use_zone(@event.meal_time_zone) do
      @location = params[:location].to_s.strip
      @since = cutoff
      @organizations = @event.event_organizations.paths
      @departments = departments
      @audience = [ @organizations[params[:organization]], *@departments.values_at(*department_ids) ].compact.join(" + ")
      @groups = GROUPS
      @audience = [ @audience, GROUPS.values_at(*group_ids).join(" + ") ].compact_blank.join(" · ")
      @filters = { groups: group_ids, location: @location, since: @since.strftime("%Y-%m-%dT%H:%M"), organization: params[:organization].to_s, departments: department_ids }
      scope = on_site("dashboard")
      @people = scope.includes(person: :capwatch_member).to_a
      @profiles = roster.profiles(@people)
      @people.select! { |a| matches_group?(@profiles.fetch(a.person_id)) } if group_ids.any?
      history = AttendeeMovement.where(action: "location_scan", attendee_id: @people.map(&:id))
      unless params[:live]
        locations = @event.meal_locations + @people.map(&:location) + history.distinct.pluck(:location)
        @locations = locations.compact_blank.uniq(&:downcase).sort_by(&:downcase)
      end
      @scans = if @location.present?
        history.where(created_at: @since..).where("LOWER(location) = LOWER(?)", @location).group(:attendee_id).maximum(:created_at)
      else
        {}
      end
      @total = @people.size
      @view = %w[missing scanned].include?(params[:view]) && @location.present? ? params[:view] : "all"
      @people.reject! { |a| @scans.key?(a.id) } if @view == "missing"
      @people.select! { |a| @scans.key?(a.id) } if @view == "scanned"
      @people.sort_by! { |a| [ a.location.to_s.downcase, @profiles.fetch(a.person_id).name.downcase ] }
      render partial: "report" if params[:live]
    end
  end

  def create
    location = params[:location].to_s.strip
    code = params[:scan_code].to_s.strip
    name = nil
    change do
      require_permission!("relocate")
      scope = on_site("relocate")
      attendee = scope.joins(:person).find_by(people: { capid: code }) if code.match?(/\A[0-9]+\z/)
      profile = roster.profile(attendee) if attendee
      unless profile && matches_group?(profile)
        raise ArgumentError, "No signed-in, on-site match within your access and selected filters."
      end

      require_permission!("relocate", attendee)
      @changed_attendees = [ attendee ]
      operations.move!(attendee, movement: "relocate", location: location, location_scan: true)
      name = profile.name
    end
    message = "#{name} · #{location}"
    respond_to do |format|
      format.json { render json: { message: message } }
      format.html { redirect_to event_location_scan_path(@event, params.permit(:location, :since, :organization, :view, departments: [], groups: [])), notice: message, status: :see_other }
    end
  end

  private
    def group_ids
      @group_ids ||= Array(params[:groups]).map(&:to_s).compact_blank.uniq
    end

    def matches_group?(profile)
      group_ids.empty? || group_ids.intersect?(profile.staff_groups) ||
        (group_ids.include?("student") && (profile.student? || profile.attendee.student?))
    end

    def cutoff
      return Time.current.change(sec: 0) if params[:since].blank?

      value = Time.zone.strptime(params[:since].to_s, "%Y-%m-%dT%H:%M")
      return value if value && value <= Time.current && value.strftime("%Y-%m-%dT%H:%M") == params[:since]

      raise ArgumentError
    rescue ArgumentError
      raise ArgumentError, "Choose a valid scan start at or before the current time."
    end

    def on_site(key)
      scope = @event.attendees.where(status: "present")
      ids = permissions.person_ids(key)
      scope = scope.where(person_id: ids) if ids
      return scope if params[:organization].blank? && department_ids.empty?

      people = department_members
      if params[:organization].present?
        units = organization_tree
        [ @event.staff_assignments, @event.students ].each do |records|
          people.merge(records.where(event_organization_id: units).pluck(:person_id))
        end
      end
      scope.where(person_id: people.to_a)
    end

    def departments
      @department_names ||= @event.event_departments.where(id: @event.staff_assignments.select(:event_department_id))
        .order(:name).pluck(:id, :name).to_h
    end

    def department_ids
      @department_ids ||= Array(params[:departments]).map(&:to_s).compact_blank.uniq
    end

    def department_members
      return Set.new if department_ids.empty?
      raise ArgumentError, "Select departments in this event." unless (department_ids - departments.keys).empty?

      positions = @event.staff_assignments.index_by(&:id)
      positions.each_value.with_object(Set.new) do |position, people|
        cursor = position
        cursor = positions[cursor.manager_id] while cursor && !cursor.event_department_id
        people << position.person_id if cursor && department_ids.include?(cursor.event_department_id)
      end
    end

    def organization_tree
      root = @event.event_organizations.find_by(id: params[:organization].to_s)
      raise ArgumentError, "Select an organization in this event." unless root

      children = @event.event_organizations.pluck(:parent_id, :id).group_by(&:first)
      units = [ root.id ]
      units.each { |id| units.concat(children.fetch(id, []).map(&:last)) }
      units
    end

    def operation_failed(error)
      return super unless request.format.json?

      message = error.is_a?(ArgumentError) ? error.message : "Unable to save location. Check the attendee and location."
      render json: { message: message }, status: :unprocessable_entity
    end
end
