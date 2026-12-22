class MealSettingsController < ApplicationController
  before_action :load_event

  def edit
  end

  def update
    fields = params.expect(event: %i[meal_names meal_locations meal_time_zone])
    %i[meal_names meal_locations].each do |key|
      fields[key] = fields.fetch(key).lines.map(&:strip).compact_blank.uniq(&:downcase)
    end
    if @event.update(fields)
      redirect_to event_meals_path(@event), notice: "Meal settings saved.", status: :see_other
    else
      render :edit, status: :unprocessable_content
    end
  end

  private
    def load_event
      @event = authorize Event.friendly.find(params[:event_id]), :manage_meals?
    end
end
