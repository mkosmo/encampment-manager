class MyUnitsController < AccountabilityBaseController
  def show
    @unit = unit_roster(policy(@event))
    @rows = @unit.rows
    @check = @event.attendance_checks.find_by(closed_at: nil)
    @entries = entries(@check, @unit.attendees.values)
    @no_shows = @unit.attendees.values.count { |a| a.status == "absent" }
    @on_site = @unit.attendees.values.count { |a| a.status == "present" }
    @markable = markable(@unit, @entries)
    render partial: "roster" if params[:live] == "1"
  end

  def create
    selected = Array(params[:selected]).uniq
    raise ArgumentError, "Select at least one attendee." if selected.empty?

    location = params[:location].to_s.strip
    raise ArgumentError, "Enter a location." if location.blank?

    confirmed = 0
    change do |current|
      unit = unit_roster(current)
      check = @event.attendance_checks.find_by(closed_at: nil)
      raise ArgumentError, "The open check changed. Review attendance again." unless check&.id.to_s == params[:check_id].to_s

      pending = entries(check, unit.attendees.values)
      allowed = markable(unit, pending)
      @changed_attendees = []
      selected.each do |value|
        id, revision = value.to_s.split(":", 2)
        attendee = allowed[id]
        raise Pundit::NotAuthorizedError unless attendee
        raise ArgumentError, "Attendance changed. Review the roster again." unless revision == attendee.lock_version.to_s

        @changed_attendees << attendee
        if pending[id]&.status == "pending" && permitted?("confirm", attendee)
          operations.confirm!(check.id, attendee, location)
          confirmed += 1
        else
          operations.mark_present!(attendee, location)
        end
      end
    end
    message = "Marked #{selected.size} present at #{location}."
    message += " Confirmed #{confirmed} for the open check." if params[:check_id].present?
    redirect_to dashboard, notice: message, status: :see_other
  end

  private
    def access_rule = :my_unit?

    def dashboard
      event_my_unit_path(@event, unit: params[:unit].presence)
    end

    def unit_roster(current)
      Accountability::UnitRoster.new(@event, current, params[:unit].to_s)
    end

    def markable(unit, entries)
      return {} if @event.accountability_closed? || @event.accountability_phase == "preparation"

      unit.attendees.values.select do |attendee|
        next false unless attendee.status == "present"

        unit.can_mark?(attendee.person_id) || permitted?("relocate", attendee) ||
          (entries[attendee.id]&.status == "pending" && permitted?("confirm", attendee))
      end.index_by(&:id)
    end

    def entries(check, attendees)
      return {} unless check

      check.entries.where(attendee_id: attendees.map(&:id)).index_by(&:attendee_id)
    end
end
