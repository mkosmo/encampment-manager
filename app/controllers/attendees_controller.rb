class AttendeesController < AccountabilityBaseController
  include MemberNoteDisplay

  def show
    @attendee = @event.attendees.find_by_url!(params.expect(:id))
    require_permission!("details", @attendee)
    @profile = roster.profile(@attendee)
    @window = @event.current_arrival_window
    loans = @event.room_key_loans.where(person_id: @attendee.person_id)
    @keys_revision = loans.outstanding_revision
    if @keys_revision && policy(@event).housing?
      visible = @event.room_keys.where(dorm_room_id: policy(@event).visible_rooms.select(:id))
      if loans.where(returned_at: nil, room_key_id: visible.select(:id)).exists?
        filter = @profile.capid.present? ? { capid: @profile.capid } : { person_id: @attendee.person_id }
        @return_keys_path = event_room_keys_path(@event, tab: "returns", **filter)
      end
    end
    return render partial: "profile" if params[:details] == "1"

    load_note_history(@attendee.person_id)
    @check = @event.attendance_checks.find_by(closed_at: nil)
    @entry = @check&.entries&.find_by(attendee: @attendee)
    @history = @attendee.movements.includes(user: { person: :capwatch_member }).order(created_at: :desc)
  end

  def move
    permission = params.expect(:movement)
    if permission == "sign_in"
      permission = "override_sign_in" if params[:exception] == "override"
      permission = %w[sign_in override_sign_in] if params[:exception] == "approved"
    end
    update_attendee(*permission) do
      raise ActiveRecord::StaleObjectError.new(@attendee, "move") unless params[:revision].to_s == @attendee.lock_version.to_s

      if params[:movement] == "sign_in" && params[:profile_revision] != @profile.revision
        raise ArgumentError, "Attendee details changed. Verify the current information before signing in."
      end

      operations.move!(@attendee, params.permit(:movement, :location, :responsible_party, :minutes, :verified, :exception, :reason, :keys_confirmation))
    end
  end

  def sign_in_approval
    update_attendee("override_sign_in") do
      unless params[:revision].to_s == @attendee.lock_version.to_s
        raise ActiveRecord::StaleObjectError.new(@attendee, "sign_in_approval")
      end

      if params[:decision] == "approve" && @attendee.can_preapprove_sign_in? && !@attendee.sign_in_approved_by_id?
        @attendee.update!(sign_in_approved_by: current_user, sign_in_approval_reason: params.permit(:reason)[:reason].to_s.strip)
      elsif params[:decision] == "revoke" && @attendee.sign_in_approved_by_id?
        @attendee.update!(sign_in_approved_by: nil, sign_in_approval_reason: nil)
      else
        raise ArgumentError, "Sign-in approval is no longer available."
      end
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
    @attendee = @event.attendees.find_by_url!(params.expect(:id))
    require_permission!("print", @attendee)
    raise ActiveRecord::RecordNotFound unless %w[checklist luggage].include?(params[:kind])

    @checklist = params[:kind] == "checklist"
    @profile = roster.profile(@attendee)
    @label = Accountability::Label.new(@profile)
    render layout: false
  end

  private
    def update_attendee(*permissions)
      change do
        @attendee = @event.attendees.find_by_url!(params.expect(:id))
        @changed_attendees = [ @attendee ]
        unless permissions.any? { |key| permitted?(key, @attendee) }
          raise Pundit::NotAuthorizedError
        end
        @profile = roster.profile(@attendee)
        yield
      end
      redirect_to event_attendee_path(@event, @attendee), notice: "Saved for #{@profile.name}.", status: :see_other
    end
end
