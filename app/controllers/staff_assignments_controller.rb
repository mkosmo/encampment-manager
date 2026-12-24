class StaffAssignmentsController < ApplicationController
  around_action :with_event
  before_action :load_position, only: %i[edit update destroy]

  def new
    if params[:person_id].present?
      authorize @event, :manage_staff?
      @selected_person = policy_scope(Person).find(params[:person_id])
      @identifier = @selected_person.staff_identifier
    end
    @position = @event.staff_assignments.new(manager_id: params[:manager_id])
    check_manager!
    render_form
  end

  def create
    attributes = params.expect(staff_assignment: %i[identifier manager_id title department event_organization_id])
    check_access_fields!(attributes)
    @identifier = attributes.delete(:identifier)
    @position = @event.staff_assignments.new(attributes)
    check_manager!
    @position.access_approved = policy(@event).manage_staff?
    @position.person = Person.for_staff(@identifier)
    save_position
  end

  def edit
    render_form
  end

  def update
    attributes = params.expect(staff_assignment: %i[manager_id title department event_organization_id])
    check_access_fields!(attributes)
    if !policy(@event).manage_staff? && attributes.fetch(:manager_id, @position.manager_id) != @position.manager_id
      raise Pundit::NotAuthorizedError
    end
    @position.assign_attributes(attributes)
    check_manager!
    save_position
  end

  def destroy
    if @position.destroy
      finish_edit("Staff position removed.")
    elsif turbo_frame_request?
      render_form(status: :unprocessable_content)
    else
      redirect_to event_path(@event, anchor: "staff"), alert: "Reassign direct reports before removing this position.",
        status: :see_other
    end
  end

  private
    # Serialize edits so concurrent changes cannot introduce a reporting loop.
    def with_event
      @event = Event.friendly.find(params[:event_id])
      action = lambda do
        authorize @event, :staff_editor?
        yield
      end
      return action.call if action_name.in?(%w[new edit])

      @event.with_lock { action.call }
    end

    def load_position
      @position = @event.staff_assignments.find(params[:id])
      check_manager!
    end

    # Both fields can grant access to other people’s data.
    def check_access_fields!(attributes)
      if (attributes.key?(:event_organization_id) || attributes.key?(:department)) && !policy(@event).manage_roster?
        raise Pundit::NotAuthorizedError
      end
    end

    def check_manager!
      raise Pundit::NotAuthorizedError unless policy(@event).manage_reports?(@position.manager_id)
    end

    def save_position
      if @position.save
        finish_edit("Staff position saved.")
      else
        render_form(status: :unprocessable_content)
      end
    end

    def finish_edit(message)
      visible = policy(@event).show?
      if turbo_frame_request?
        @message = message
        @event = Event.find(@event.id) if visible
        @lost_access = !visible
        render :saved, formats: [ :html ]
      else
        redirect_to visible ? event_path(@event, anchor: "staff") : events_path, notice: message, status: :see_other
      end
    end

    def render_form(status: :ok)
      permissions = policy(@event)
      @organizations = permissions.manage_roster? ? @event.event_organizations.paths.to_a.map(&:reverse) : []
      @managers = []
      if permissions.manage_staff?
        @managers << [ "Activity director · #{@event.activity_director.staff_name}", "" ]
      end
      StaffHierarchy.new(@event).rows(except: @position.id).each do |row|
        next unless permissions.manage_reports?(row.position.id)
        next if @position.persisted? && !permissions.manage_staff? && row.position.id != @position.manager_id

        @managers << [ row.label, row.position.id ]
      end
      render :form, status: status
    end
end
