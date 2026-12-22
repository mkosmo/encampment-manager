class MealsController < ApplicationController
  before_action :load_event
  rescue_from Meal::CountError, ActiveRecord::RecordInvalid, ArgumentError, with: :count_error

  def index
    skip_policy_scope # Only meals belonging to the authorized event.
    @meals = @event.meals.order(created_at: :desc)
    @totals = @event.meals.totals
    @present = @event.attendees.where(status: "present").count
  end

  def show
    load_counts
  end

  def live
    load_counts
    render partial: "counts"
  end

  def create
    change(:manage_meals?) do
      raise Meal::CountError, "Accountability is closed." if @event.accountability_closed?

      @meal = @event.meals.create!(params.expect(meal: %i[name location guests]).merge(
        user: current_user, on_site: @event.attendees.where(status: "present").count))
    end
    redirect_to event_meal_path(@event, @meal), status: :see_other
  end

  def close
    change(:manage_meals?) do
      @meal.update!(closed_at: Time.current) unless @meal.closed_at?
    end
    redirect_to event_meals_path(@event), notice: "Meal closed.", status: :see_other
  end

  def reopen
    change(:manage_meals?) do
      raise Meal::CountError, "Accountability is closed." if @event.accountability_closed?

      @meal.update!(closed_at: nil) if @meal.closed_at?
    end
    redirect_to event_meal_path(@event, @meal), notice: "Meal reopened. Previous counts retained.", status: :see_other
  end

  def record
    message = change(:count_meals?) do
      @meal.record!(current_user, params[:token], params.permit(:scan_code, :quantity))
    end
    if params.key?(:scan_code)
      ActiveRecord.after_all_transactions_commit do
        Turbo::StreamsChannel.broadcast_update_to(@event, :accountability, target: "accountability-signal",
          html: '<span data-accountability-target="signal"></span>')
      rescue StandardError => error
        Rails.logger.warn("Meal location broadcast failed (#{error.class})")
      end
    end
    respond_to do |format|
      format.json { render json: { message: message } }
      format.html { redirect_to event_meal_path(@event, @meal), notice: message, status: :see_other }
    end
  end

  def undo
    message = change(:count_meals?) { @meal.undo!(current_user, params[:entry_id]) }
    redirect_to event_meal_path(@event, @meal), notice: message, status: :see_other
  end

  private
    def load_event
      response.headers["Cache-Control"] = "no-store"
      @event = authorize Event.friendly.find(params[:event_id]), :count_meals?
    end

    def change(permission)
      @event.with_lock do
        raise Pundit::NotAuthorizedError unless EventPolicy.new(current_user, @event).public_send(permission)

        @meal = @event.meals.find(params[:id]) unless action_name == "create"
        yield
      end
    end

    def load_counts
      @meal = @event.meals.find(params[:id])
      entries = @meal.entries.counted
      @identified, @anonymous = entries.pick(Arel.sql("COUNT(attendee_id)"),
        Arel.sql("COALESCE(SUM(quantity) FILTER (WHERE attendee_id IS NULL), 0)"))
      @last = entries.where(user: current_user, attendee_id: nil).order(created_at: :desc).first
    end

    def count_error(error)
      respond_to do |format|
        format.json { render json: { message: error.message }, status: :unprocessable_content }
        format.html do
          path = @meal&.persisted? ? event_meal_path(@event, @meal) : event_meals_path(@event)
          redirect_to path, alert: error.message, status: :see_other
        end
      end
    end
end
