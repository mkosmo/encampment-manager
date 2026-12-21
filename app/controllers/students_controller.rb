class StudentsController < ApplicationController
  before_action :load_event

  def edit
    @student = @event.students.find(params[:id])
    load_organizations
  end

  def update
    @event.with_lock do
      authorize @event, :manage_roster?
      @student = @event.students.find(params[:id])
      attrs = params.expect(student: %i[shirt_size_override event_organization_id])
      if @event.shirt_sizes_locked? && attrs.key?(:shirt_size_override)
        authorize @event, :lock_shirt_sizes?
        attrs.require(:shirt_size_override)
      end
      @student.update!(attrs)
    end
    redirect_to event_roster_path(@event, anchor: "student_#{@student.id}"), notice: "Student updated.", status: :see_other
  rescue ActiveRecord::RecordInvalid
    load_organizations
    render :edit, status: :unprocessable_content
  end

  private
    def load_event
      @event = authorize Event.friendly.find(params[:event_id]), :manage_roster?
      response.headers["Cache-Control"] = "no-store"
    end

    def load_organizations
      @organizations = @event.event_organizations.paths.slice(*@event.event_organizations.where(student_assignable: true).ids)
    end
end
