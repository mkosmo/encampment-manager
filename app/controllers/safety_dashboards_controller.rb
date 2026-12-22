class SafetyDashboardsController < ApplicationController
  before_action :load_event

  def show
    @weather = Weather::Report.for(@event)
  end

  def conditions
    render partial: "conditions", locals: { weather: Weather::Report.for(@event), compact: params[:compact] == "1" }
  end

  def refresh
    Weather::Report.new.call(@event, force: true)
    redirect_to event_safety_dashboard_path(@event), status: :see_other
  end

  def update
    if @event.update(params.expect(event: %i[metar_station weather_latitude weather_longitude]))
      redirect_to event_safety_dashboard_path(@event), notice: "Weather location saved.", status: :see_other
    else
      render :show, status: :unprocessable_content
    end
  end

  private
    def load_event
      no_store
      @event = authorize Event.friendly.find(params[:event_id]), :show?
      authorize @event, :manage_safety? if %w[update refresh].include?(action_name)
    end
end
