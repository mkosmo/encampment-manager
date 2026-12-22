class ScheduledMealsController < ApplicationController
  before_action :load_event
  around_action :event_time
  rescue_from Meal::CountError do |error|
    redirect_to event_meals_path(@event), alert: error.message, status: :see_other
  end

  def new
    @schedule = @event.scheduled_meals.new
    @bulk = params[:bulk] == "1"
    if @bulk
      @first_date = [ @event.start_date, Date.current ].compact.max
      @last_date = [ @event.end_date, @first_date ].compact.max
    end
  end

  def create
    params[:bulk] == "1" ? save_batch : save_schedule(:new)
  end

  def edit
    @schedule = pending.find(params[:id])
  end

  def update
    save_schedule(:edit)
  end

  def destroy
    change { pending.find(params[:id]).destroy! }
    redirect_to event_meals_path(@event), notice: "Scheduled meal cancelled.", status: :see_other
  end

  def open
    meal = change { @event.scheduled_meals.find(params[:id]).open!(current_user) }
    redirect_to event_meal_path(@event, meal), status: :see_other
  end

  private
    def load_event
      @event = authorize Event.friendly.find(params[:event_id]), :manage_meals?
    end

    def event_time(&block)
      Time.use_zone(@event.meal_time_zone, &block)
    end

    def pending
      @event.scheduled_meals.where(meal_id: nil)
    end

    def change
      @event.with_lock do
        raise Pundit::NotAuthorizedError unless EventPolicy.new(current_user, @event).manage_meals?

        yield
      end
    end

    def save_batch
      @bulk = true
      fields = params.expect(scheduled_meal: %i[name location guests meal_date last_date start_time end_time])
      @first_date, @last_date = fields.values_at(:meal_date, :last_date)
      @start_time, @end_time = fields.values_at(:start_time, :end_time)
      result = change do
        @schedule = @event.scheduled_meals.new(fields.slice(:name, :location, :guests))
        @schedule.user = current_user
        ScheduledMealBatch.new(@schedule).save(@first_date, @last_date, @start_time, @end_time)
      end
      if result
        redirect_to event_meals_path(@event), status: :see_other,
          notice: "Scheduled #{result.created} meals. Skipped #{result.skipped} existing meals."
      else
        render :new, status: :unprocessable_content
      end
    end

    def save_schedule(template)
      saved = change do
        @schedule = template == :new ? pending.new : pending.find(params[:id])
        fields = params.expect(scheduled_meal: %i[name location guests meal_date start_time end_time])
        @schedule.assign_attributes(fields.slice(:name, :location, :guests))
        if fields.key?(:meal_date) || fields.key?(:start_time) || fields.key?(:end_time)
          @schedule.set_window(fields[:meal_date], fields[:start_time], fields[:end_time])
        end
        @schedule.user = current_user
        @schedule.save(context: :planning)
      end
      if saved
        redirect_to event_meals_path(@event), notice: "Meal scheduled.", status: :see_other
      else
        render template, status: :unprocessable_content
      end
    end
end
