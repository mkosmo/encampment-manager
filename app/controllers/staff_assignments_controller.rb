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
    check_organization!(attributes)
    @identifier = attributes.delete(:identifier)
    @position = @event.staff_assignments.new(attributes)
    check_manager!
    @position.person = Person.for_staff(@identifier)
    save_position
  end

  def edit
    render_form
  end

  def update
    attributes = params.expect(staff_assignment: %i[manager_id title department event_organization_id])
    check_organization!(attributes)
    @position.assign_attributes(attributes)
    check_manager!
    save_position
  end

  def destroy
    if @position.destroy
      destination = policy(@event).show? ? event_path(@event, anchor: "staff") : events_path
      redirect_to destination, notice: "Staff position removed.", status: :see_other
    else
      redirect_to event_path(@event, anchor: "staff"), alert: "Reassign direct reports before removing this position.",
        status: :see_other
    end
  end

  private
    # Serialize edits so concurrent changes cannot introduce a reporting loop.
    def with_event
      @event = Event.find(params[:event_id])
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

    # Assigning an organization grants access to its student roster.
    def check_organization!(attributes)
      if attributes.key?(:event_organization_id) && !policy(@event).manage_roster?
        raise Pundit::NotAuthorizedError
      end
    end

    def check_manager!
      raise Pundit::NotAuthorizedError unless policy(@event).manage_reports?(@position.manager_id)
    end

    def save_position
      if @position.save
        redirect_to event_path(@event, anchor: "staff"), notice: "Staff position saved.", status: :see_other
      else
        render_form(status: :unprocessable_content)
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
        @managers << [ row.label, row.position.id ] if permissions.manage_reports?(row.position.id)
      end
      render :form, status: status
    end
end
