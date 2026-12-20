class AttendeesController < AccountabilityBaseController
  include MemberNoteDisplay

  def show
    @attendee = @event.attendees.find(params[:id])
    require_permission!("details", @attendee)
    @profile = roster.profile(@attendee)
    @window = @event.current_arrival_window
    return render partial: "profile" if params[:details] == "1"

    load_note_history(@attendee.person_id)
    @check = @event.attendance_checks.find_by(closed_at: nil)
    @entry = @check&.entries&.find_by(attendee: @attendee)
    @history = @attendee.movements.includes(user: { person: :capwatch_member }).order(created_at: :desc)
  end

  def move
    update_attendee(params[:movement]) do
      raise ActiveRecord::StaleObjectError.new(@attendee, "move") unless params[:revision].to_s == @attendee.lock_version.to_s

      if params[:movement] == "sign_in" && params[:profile_revision] != @profile.revision
        raise ArgumentError, "Attendee details changed. Verify the current information before signing in."
      end

      operations.move!(@attendee, params.permit(:movement, :location, :responsible_party, :minutes, :verified))
    end
  end

  def late
    update_attendee("late") do
      unless @attendee.status == "expected" && !@event.accountability_closed?
        raise ArgumentError, "Only people who have not arrived can be marked expected late."
      end
      raise ActiveRecord::StaleObjectError.new(@attendee, "late") unless params[:revision].to_s == @attendee.lock_version.to_s

      late = params[:expected_late] == "1"
      @attendee.update!(expected_late: late, late_note: late ? params[:late_note] : nil)
    end
  end

  def label
    @attendee = @event.attendees.find(params[:id])
    require_permission!("print", @attendee)
    raise ActiveRecord::RecordNotFound unless %w[checklist luggage].include?(params[:kind])

    @checklist = params[:kind] == "checklist"
    @barcode_type = @checklist ? @event.checklist_barcode_type : @event.luggage_barcode_type
    @profile = roster.profile(@attendee)
    @label = Accountability::Label.new(@profile)
    render layout: false
  end

  private
    def update_attendee(permission)
      change do
        @attendee = @event.attendees.find(params[:id])
        require_permission!(permission, @attendee)
        @profile = roster.profile(@attendee)
        yield
      end
      redirect_to event_attendee_path(@event, @attendee), notice: "Saved for #{@profile.name}.", status: :see_other
    end
end
