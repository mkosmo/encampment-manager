require "csv"

class AccountabilitiesController < AccountabilityBaseController
  def show
    load_report
  end

  def checks
    load_report(checks: true)
    return if performed?

    render :show
  end

  def live
    load_report(checks: params[:checks] == "1")
    render partial: "report" unless performed?
  end

  def report
    authorize @event, :export?
    load_report(paginate: false, checks: params[:check_id].present?)
    return if performed?

    csv = CSV.generate do |file|
      file << [ "Name", "CAPID", "Assignment", "Organization", "Cadet", "Current status", "Last location",
        "Last seen UTC", "Return due UTC", "Check", "Check status", "Confirmed UTC", "Home unit", "Shirt size", "Review", "Expected window", "Arrival window", "Expected late", "Late note" ]
      @people.each do |person|
        entry = @entries[person.id]
        profile = @profiles.fetch(person.person_id)
        values = [ profile.name, profile.capid, profile.assignment, profile.organization, profile.cadet?,
          person.status_label, person.location, person.last_seen_at&.utc&.iso8601,
          person.return_due_at&.utc&.iso8601, @check&.name, entry&.status, entry&.confirmed_at&.utc&.iso8601,
          profile.home_unit, profile.shirt_size, profile.warning, person.arrival_window&.name,
          person.arrived_window&.name, person.expected_late?, person.late_note ]
        file << values.map { |value| value.to_s.match?(/\A\s*[=+@-]/) ? "'#{value}" : value }
      end
    end
    send_data csv, filename: "accountability-#{Date.current}.csv", type: "text/csv"
  end

  def snapshot
    change(:manage_roster?) { roster.freeze! }
    redirect_to dashboard, notice: "Attendee roster created. Start in-processing to record arrivals.", status: :see_other
  end

  def additions
    authorize @event, :manage_roster?
    @candidates = roster.additions
  end

  def add
    change(:manage_roster?) { roster.add!(params[:person_id]) }
    redirect_to dashboard, notice: "Attendee added.", status: :see_other
  end

  def start
    change(:windows?) do
      raise ArgumentError, "Create the roster first." unless @event.roster_frozen_at
      raise ArgumentError, "In-processing has already started." unless @event.accountability_phase == "preparation"

      raise ArgumentError, "Open a named arrival window instead." if @event.arrival_windows.exists?

      @event.update!(processing_started_at: Time.current, accountability_phase: "in_processing")
    end
    redirect_to dashboard, notice: "In-processing started.", status: :see_other
  end

  def review
    authorize @event, :windows?
    raise ArgumentError, "In-processing is not open." unless @event.in_processing?

    load_report(paginate: false)
    @people.select! { |person| person.arrival_window_id == @current_window.id } if @current_window
    @late = @people.select(&:expected_late?)
    @expected = @people.select { |person| person.status == "expected" && !person.expected_late? }
    @arrivals = @people.select { |person| person.report_status == "arrived" }
    @absent = @people.select { |person| person.status == "absent" }
  end

  def finish
    change(:windows?) do
      raise Pundit::NotAuthorizedError if params[:no_show_ids].present? && !event_wide?("no_show")

      operations.finish_processing!(Array(params[:no_show_ids]), params[:review_revision])
    end
    redirect_to dashboard, notice: "In-processing closed. Accountability is active.", status: :see_other
  end

  def transition
    change(:manage_roster?) { operations.transition!(params[:from], params[:to], keys_confirmation: params[:keys_confirmation]) }
    redirect_to dashboard, notice: "Accountability phase updated.", status: :see_other
  end

  def scan
    attendee = scanned_attendee
    require_permission!("details", attendee)
    redirect_to event_attendee_path(@event, attendee), status: :see_other
  end

  def check
    change(:checks?) { operations.start_check!(params[:name]) }
    redirect_to dashboard, notice: "Attendance check started.", status: :see_other
  end

  def confirm
    change do
      person = params[:attendee_id].present? ? @event.attendees.find(params[:attendee_id]) : scanned_attendee
      require_permission!("confirm", person)
      @changed_attendees = [ person ]
      operations.confirm!(params[:check_id], person, params[:location])
      @confirmed_name = roster.profile(person).name
    end
    redirect_to dashboard, notice: "Checked in #{@confirmed_name}.", status: :see_other
  end

  def close
    change(:checks?) { operations.close!(params[:check_id]) }
    redirect_to dashboard, notice: "Check closed. Unconfirmed names remain in the report.", status: :see_other
  end

  def delete_check
    change(:delete_checks?) do
      @event.attendance_checks.find(params[:check_id]).destroy!
    end
    redirect_to dashboard, notice: "Attendance check deleted. Individual check-in logs were retained.", status: :see_other
  end

  private
    def dashboard
      return checks_event_accountability_path(@event) if %w[check confirm close delete_check].include?(action_name)

      super
    end

    def scanned_attendee
      code = params[:scan_code].to_s.strip
      ids = permissions.person_ids(action_name == "confirm" ? "confirm" : "details")
      scope = @event.attendees
      scope = scope.where(person_id: ids) if ids
      person = scope.joins(:person).find_by(people: { capid: code }) if code.match?(/\A[0-9]+\z/)
      raise ArgumentError, "No roster match. Try scanning again or search by name." unless person

      person
    end

    def load_report(paginate: true, checks: false)
      @checking = checks
      @entries = {}
      attendees = @event.attendees
      ids = permissions.person_ids(action_name == "report" ? "export" : "dashboard")
      attendees = attendees.where(person_id: ids) if ids
      if checks || !paginate
        @checks = @event.attendance_checks.order(created_at: :desc).to_a
        @check = params[:check_id].present? ? @checks.find { |check| check.id == params[:check_id] } : @checks.first
        if params[:check_id].present? && !@check
          return redirect_to checks_event_accountability_path(@event), alert: "This attendance check is no longer available."
        end
        if @check
          entries = @check.entries
          entries = entries.where(attendee_id: attendees.select(:id)) if ids
          @entries = entries.index_by(&:attendee_id)
        end
        attendees = attendees.where(id: @entries.keys) if checks
      end
      @windows = @event.arrival_windows.order(:created_at).to_a
      @current_window = @windows.find(&:open?)
      @people = attendees.includes(:arrival_window, :arrived_window, person: :capwatch_member).to_a
      @profiles = roster.profiles(@people)
      @pending = @entries.values.count { |entry| entry.status == "pending" }
      @counts = @people.map(&:report_status).tally
      @counts[""] = @people.size
      @counts["unsigned"] = @people.count(&:not_signed_in_yet?)
      @counts["late"] = @people.count(&:expected_late?)
      @overdue = @people.count(&:overdue?)
      if paginate
        @window_filter = params[:window].presence || (@current_window && !checks ? "current" : "all")
        roster_rows = case @window_filter
        when "all" then @people
        when "current" then @current_window ? @people.select { |p| p.arrival_window_id == @current_window.id } : @people
        when "none" then @people.reject(&:arrival_window_id?)
        else @people.select { |p| p.arrival_window_id == @window_filter }
        end
        @list = Accountability::AttendeeList.new(roster_rows, @profiles, @entries, params)
      else
        @people.sort_by! { |attendee| @profiles.fetch(attendee.person_id).name.downcase }
      end
    end
end
