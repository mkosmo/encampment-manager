class SafetyDashboardsController < ApplicationController
  before_action :load_event

  def show
    @weather = Weather::Report.for(@event)
  end

  def edit
  end

  def conditions
    render partial: "conditions", locals: { weather: Weather::Report.for(@event), compact: params[:compact] == "1" }
  end

  def forecast
    @forecast = Weather::Report.new.forecast(@event)
  end

  def retry_source
    source = params[:source]
    report = Weather::Report.new(only: source)
    if Weather::Report::CURRENT_SOURCES.include?(source)
      @weather = report.call(@event, force: true)
      template = :retry_source
    elsif Weather::Report::FORECAST_SOURCES.include?(source)
      @forecast = report.forecast(@event, force: true)
      template = :forecast
    else
      return head :bad_request
    end

    @limited = report.refresh_limited?
    render template, formats: [ :html ]
  end

  def refresh
    report = Weather::Report.new
    report.call(@event, force: true)
    report.forecast(@event, force: true)
    if report.refresh_limited?
      flash[:notice] = "Some weather requests were already made in the last minute. Showing the latest available data."
    end
    redirect_to event_safety_dashboard_path(@event), status: :see_other
  end

  def update
    if @event.update(params.expect(event: %i[metar_station weather_latitude weather_longitude forecast_days_before forecast_days_after]))
      redirect_to event_safety_dashboard_path(@event), notice: "Weather settings saved.", status: :see_other
    else
      render :edit, status: :unprocessable_content
    end
  end

  private
    def load_event
      no_store
      @event = authorize Event.friendly.find(params[:event_id]), :show?
      authorize @event, :manage_safety? if %w[edit update refresh retry_source].include?(action_name)
    end
end
