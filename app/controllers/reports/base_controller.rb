class Reports::BaseController < ApplicationController
  before_action :load_event

  private
    def load_event
      response.headers["Cache-Control"] = "no-store"
      @event = Event.friendly.find(params[:event_id])
    end
end
