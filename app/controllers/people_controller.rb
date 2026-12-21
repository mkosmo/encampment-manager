class PeopleController < ApplicationController
  before_action :load_context
  before_action :load_person, only: %i[edit update]

  def index
    authorize Person
    @people = policy_scope(Person).includes(:capwatch_member).order(:local_name)
    @global_admin = policy(Person).access.global_admin?
  end

  def new
    @person = authorize Person.new
    render :form
  end

  def create
    authorize Person
    fields = params.expect(person: %i[capid local_name local_rank local_unit])
    @person = Person.new(fields)
    if @person.on_roster?
      @person.errors.add(:base, "Already in CAPWATCH. Use this CAPID directly when assigning staff.")
      return render :form, status: :unprocessable_content
    end

    # Registration Zone may already have created the identity without a local profile.
    existing = Person.find_by(capid: @person.capid) if @person.capid.present?
    if existing
      existing.with_lock do
        if existing.local_name? || existing.user.present?
          @person.errors.add(:base, "This CAPID already exists. Use the existing person or contact a global admin.")
          render :form, status: :unprocessable_content
        else
          @person = existing
          @person.assign_attributes(fields.except(:capid))
          @person.local_created_by = current_user
          save_person
        end
      end
    else
      @person.local_created_by = current_user
      save_person
    end
  rescue ActiveRecord::RecordNotUnique
    redirect_to people_path(@context), alert: "This CAPID was just added. Use the existing person.", status: :see_other
  end

  def edit
    render :form
  end

  def update
    @person.assign_attributes(params.expect(person: %i[local_name local_rank local_unit]))
    save_person
  end

  private
    def load_context
      response.headers["Cache-Control"] = "no-store"
      @context = {}
      return if params[:event_id].blank?

      @event = authorize Event.friendly.find(params[:event_id]), :manage_staff?
      @context[:event_id] = @event.to_param
      if params[:manager_id].present?
        @context[:manager_id] = @event.staff_assignments.find(params[:manager_id]).id
      end
    end

    def load_person
      @person = authorize Person.find(params[:id])
    end

    def save_person
      if @person.save(context: :local_profile)
        destination = if @event
          new_event_staff_assignment_path(@event, person_id: @person.id, manager_id: @context[:manager_id])
        else
          people_path(anchor: "person_#{@person.id}")
        end
        redirect_to destination, notice: "Local person saved.", status: :see_other
      else
        render :form, status: :unprocessable_content
      end
    end
end
