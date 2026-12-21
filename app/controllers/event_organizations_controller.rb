class EventOrganizationsController < ApplicationController
  around_action :with_event

  def new
    @organization = @event.event_organizations.new
    render_form
  end

  def create
    @organization = @event.event_organizations.new(organization_params)
    save
  end

  def edit
    render_form
  end

  def update
    @organization.assign_attributes(organization_params)
    save
  end

  def destroy
    if @organization.destroy
      redirect_to new_event_organization_path(@event), notice: "Organization removed.", status: :see_other
    else
      redirect_to edit_event_organization_path(@event, @organization), status: :see_other,
        alert: "Move child organizations, staff and students before removing this organization."
    end
  end

  private
    def with_event
      @event = Event.friendly.find(params[:event_id])
      run = lambda do
        authorize @event, :manage_roster?
        @organization = @event.event_organizations.find(params[:id]) if params[:id]
        yield
      end
      return run.call if action_name.in?(%w[new edit])

      @event.with_lock { run.call }
    end

    def organization_params
      params.expect(event_organization: %i[name parent_id student_assignable])
    end

    def save
      if @organization.save
        redirect_to new_event_organization_path(@event), notice: "Organization saved.", status: :see_other
      else
        render_form(status: :unprocessable_content)
      end
    end

    def render_form(status: :ok)
      @branches = @event.event_organizations.order(:name).group_by(&:parent_id)
      @parents = @event.event_organizations.paths(except: @organization).to_a.map(&:reverse)
      @students = @event.students.group(:event_organization_id).count
      @staff = @event.staff_assignments.group(:event_organization_id).count
      render :form, status: status
    end
end
