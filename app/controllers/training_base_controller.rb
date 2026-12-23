class TrainingBaseController < ApplicationController
  before_action :load_event
  around_action :event_time
  rescue_from ActiveRecord::StaleObjectError do
    message = "The schedule changed. Reload the draft and try again."
    if request.format.json?
      render json: { error: message }, status: :conflict
    else
      redirect_to event_training_schedule_path(@event, draft: 1), alert: message
    end
  end

  private
    def load_event
      no_store
      @event = authorize Event.friendly.find(params[:event_id]), action_name == "show" ? :show? : :manage_training?
      @edition = @event.training_edition
    end

    def event_time(&block)
      Time.use_zone(@event.meal_time_zone, &block)
    end

    def change
      @event.with_lock do
        raise Pundit::NotAuthorizedError unless EventPolicy.new(current_user, @event).manage_training?
        @edition = @event.training_edition
        yield
      end
    end
end
