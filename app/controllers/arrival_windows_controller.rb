class ArrivalWindowsController < AccountabilityBaseController
  before_action :authorize_management

  def index
    skip_policy_scope # Both collections belong to the event authorized for roster management.
    @windows = @event.arrival_windows.order(:created_at).to_a
    @current = @windows.find(&:open?)
    @people = @event.attendees.includes(:arrival_window, person: :capwatch_member).to_a
    @profiles = roster.profiles(@people)
    @people.sort_by! { |person| @profiles.fetch(person.person_id).name.downcase }
    @groups = @people.group_by(&:arrival_window_id)
  end

  def create
    change(:manage_roster?) do
      ensure_planning!
      @event.arrival_windows.create!(name: params.expect(arrival_window: [ :name ])[:name])
    end
    redirect_to dashboard, notice: "Window created.", status: :see_other
  end

  def open
    change(:manage_roster?) do
      ensure_planning!
      raise ArgumentError, "Create the attendee roster first." unless @event.roster_frozen_at
      raise ArgumentError, "Close the current window first." if @event.current_arrival_window

      window = @event.arrival_windows.find(params[:id])
      window.update!(opened_at: Time.current, closed_at: nil)
      @event.update!(processing_started_at: @event.processing_started_at || Time.current, accountability_phase: "in_processing")
    end
    redirect_to event_accountability_path(@event), notice: "Arrival window open.", status: :see_other
  end

  def assign
    change(:manage_roster?) do
      ensure_planning!
      target = params.require(:window_id)
      window = @event.arrival_windows.find(target) unless target == "none"
      selected = params.permit(selected: []).fetch(:selected, []).to_h do |value|
        id, revision = value.to_s.split(":", 2)
        [ id, revision ]
      end
      raise ArgumentError, "Select at least one attendee." if selected.empty?

      people = @event.attendees.where(id: selected.keys, status: "expected").to_a
      if people.size != selected.size || people.any? { |person| selected[person.id] != person.lock_version.to_s }
        raise ArgumentError, "The roster changed. Review your selection and try again."
      end
      people.each { |person| person.update!(arrival_window: window) }
    end
    redirect_to dashboard, notice: "Arrival expectations updated.", status: :see_other
  end

  private
    def authorize_management
      authorize @event, :manage_roster?
    end

    def ensure_planning!
      raise ArgumentError, "Reopen the active phase first." if %w[out_processing closed].include?(@event.accountability_phase)
    end

    def dashboard
      event_arrival_windows_path(@event)
    end
end
