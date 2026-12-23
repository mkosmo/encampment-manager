class TestPrintsController < ApplicationController
  before_action :no_store

  def show
    authorize :test_print
    @events = policy(:test_print).events.order(:name)
    @event = params[:event_id].present? ? @events.find(params.expect(:event_id)) : @events.first!
  end

  def label
    @event = Event.friendly.find(params.expect(:event_id))
    authorize @event, :test_print?
    @checklist = params[:kind] == "checklist"
    @label = @profile = Accountability::SampleLabel.new
    render "attendees/label", layout: false
  end
end
