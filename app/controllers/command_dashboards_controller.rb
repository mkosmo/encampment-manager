class CommandDashboardsController < ApplicationController
  before_action :load_dashboard

  def show
    @weather = Weather::Report.for(@event)
  end

  def display
    @weather = Weather::Report.for(@event)
    render :show, layout: "command_post"
  end

  def live
    render partial: "summary"
  end

  private
    def load_dashboard
      no_store
      @event = authorize Event.friendly.find(params[:event_id]), :command_dashboard?
      @display = action_name == "display" || (action_name == "live" && params[:display] == "1")
      @dashboard = CommandDashboard.new(@event)
      @permissions = policy(@event) unless @display
    end
end
