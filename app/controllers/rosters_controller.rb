class RostersController < ApplicationController
  before_action :load_event

  def show
    @manage = policy(@event).manage_roster?
    @students = policy(@event).visible_students.includes(person: :capwatch_member).order(:last_name, :first_name).to_a
    paths = @event.event_organizations.paths
    @paths = paths.slice(*@students.map(&:event_organization_id).uniq).sort_by(&:last).to_h
    @assignable = paths.slice(*@event.event_organizations.where(student_assignable: true).ids) if @manage
    @statuses = @students.map(&:registration_status).uniq.sort
    @slotting = @students.any? { |s| !s.slotted.nil? }
  end

  def preview
    upload = params[:report]
    raise RegistrationZone::Workbook::Invalid, "Choose an XLSX report." unless upload.respond_to?(:tempfile)

    book = RegistrationZone::Workbook.read(upload.tempfile)
    @refresh = RegistrationZone::Refresh.new(@event, book)
    @token = @refresh.token(current_user)
  end

  def import
    refresh = RegistrationZone::Refresh.confirm!(@event, current_user, params.expect(:preview_token))
    redirect_to event_roster_path(@event), status: :see_other,
      notice: "Roster refreshed. #{refresh.added.size} added, #{refresh.updated.size} updated, #{refresh.removed.size} removed."
  end

  def assign
    ids = params.permit(student_ids: []).fetch(:student_ids, []).compact_blank.uniq
    raise RegistrationZone::Workbook::Invalid, "Select at least one student." if ids.empty?

    @event.with_lock do
      authorize @event, :manage_roster?
      destination = params.expect(:organization_id)
      unless destination == "none"
        organization = @event.event_organizations.where(student_assignable: true).find(destination)
      end
      @event.students.find(ids).each { |student| student.update!(event_organization: organization) }
    end
    redirect_to event_roster_path(@event), notice: "Updated #{ids.size} student assignments.", status: :see_other
  end

  rescue_from RegistrationZone::Workbook::Invalid do |error|
    redirect_to event_roster_path(@event), alert: error.message, status: :see_other
  end

  rescue_from ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique do
    redirect_to event_roster_path(@event), alert: "Changes rolled back. Check the selected students and event details.",
      status: :see_other
  end

  private
    def load_event
      @event = Event.find(params[:event_id])
      authorize @event, action_name == "show" ? :view_roster? : :manage_roster?
      response.headers["Cache-Control"] = "no-store"
    end
end
