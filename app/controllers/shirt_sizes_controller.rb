class ShirtSizesController < ApplicationController
  before_action :load_event

  def show
    @students = @event.students.includes(person: :capwatch_member).order(:last_name, :first_name).to_a
    @unknown = @students.count { |student| student.effective_shirt_size.nil? }
  end

  def lock
    @event.lock_shirt_sizes! { authorize @event, :lock_shirt_sizes? }
    if @event.shirt_sizes_locked?
      redirect_to event_shirt_sizes_path(@event), notice: "T-shirt sizes locked.", status: :see_other
    else
      redirect_to event_shirt_sizes_path(@event), alert: "Import students before locking sizes.", status: :see_other
    end
  rescue Event::ShirtSizeLockError
    redirect_to event_shirt_sizes_path(@event), status: :see_other,
      alert: "The lock could not be saved. No sizes were changed. Ask an administrator to restart Rails and try again."
  end

  def update
    @event.with_lock do
      authorize @event, :lock_shirt_sizes?
      return head :conflict unless @event.shirt_sizes_locked?

      return redirect_to event_shirt_sizes_path(@event), alert: "Choose a student." if params[:student_id].blank?

      student = @event.students.find(params.expect(:student_id))
      if params[:edit_items] == "1"
        return redirect_to edit_event_apparel_exclusion_path(@event, student.person_id), status: :see_other
      end
      size = params.expect(:shirt_size_override)
      return head :unprocessable_content unless Student::SHIRT_SIZES.include?(size)

      student.update!(shirt_size_override: size)
    end
    redirect_to event_shirt_sizes_path(@event), notice: "Ordered T-shirt size corrected.", status: :see_other
  end

  private
    def load_event
      @event = Event.friendly.find(params[:event_id])
      authorize @event, :lock_shirt_sizes? if action_name == "show"
      response.headers["Cache-Control"] = "no-store"
    end
end
