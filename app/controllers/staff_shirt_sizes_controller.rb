class StaffShirtSizesController < ApplicationController
  before_action :load_event

  def index
    authorize @event, :manage_staff?
    @staff = staff.includes(:capwatch_member).sort_by { |person| person.staff_name.downcase }
    @sizes = @event.staff_shirt_sizes.pluck(:person_id, :size).to_h
  end

  def update
    size = nil
    @event.with_lock do
      authorize @event, :manage_staff?
      size = params.expect(:size) unless params[:size] == ""
      return head :unprocessable_content if size && !Student::SHIRT_SIZES.include?(size)

      @person = staff.find(params[:person_id])
      record = @event.staff_shirt_sizes.find_or_initialize_by(person: @person)
      if size
        record.update!(size: size)
      elsif record.persisted?
        record.destroy!
      end
    end

    if turbo_frame_request?
      render partial: "row", locals: { person: @person, size: size, saved: true }
    else
      redirect_to event_staff_shirt_sizes_path(@event), status: :see_other, notice: "Staff T-shirt size saved."
    end
  end

  private
    def load_event
      @event = policy_scope(Event).friendly.find(params[:event_id])
      response.headers["Cache-Control"] = "no-store"
    end

    def staff
      Person.where(id: @event.staff_assignments.select(:person_id)).or(Person.where(id: @event.activity_director_id))
    end
end
