class EventsController < ApplicationController
  def index
    authorize Event
    @events = policy_scope(Event).includes(:organization).order(:name)
    @organizations = policy_scope(CAPWATCH::Organization).order(:name)
    @hosts = policy(Event).access.organizations(:admin).order(:name)
  end

  def create
    event = Event.new(params.expect(event: [ :name, :orgid ]))
    authorize event
    if event.save
      redirect_to root_path, notice: "Event created.", status: :see_other
    else
      redirect_to root_path, alert: event.errors.full_messages.to_sentence, status: :see_other
    end
  end
end
