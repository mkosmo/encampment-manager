class EventsController < ApplicationController
  before_action :load_event, only: %i[show edit update]

  def index
    authorize Event
    @event = Event.new
    load_dashboard
  end

  def show
  end

  def create
    @event = Event.new(event_params)
    authorize @event
    if @event.save
      redirect_to @event, notice: "Event created.", status: :see_other
    else
      load_dashboard
      render :index, status: :unprocessable_content
    end
  end

  def edit
    load_owners
  end

  def update
    @event.assign_attributes(event_params)
    authorize @event, :transfer? if @event.orgid_changed?
    if @event.save
      redirect_to @event, notice: "Event updated.", status: :see_other
    else
      load_owners
      render :edit, status: :unprocessable_content
    end
  end

  private
    def load_event
      @event = authorize Event.find(params[:id])
    end

    def event_params
      params.expect(event: %i[name orgid activity_director_identifier start_date end_date description registration_zone_url
        checklist_barcode_type luggage_barcode_type])
    end

    def load_dashboard
      @events = policy_scope(Event).includes(:organization).order(:name)
      @hosts = policy(Event).access.organizations(:admin).alphabetical
    end

    def load_owners
      @hosts = policy(@event).access.organizations(:admin).alphabetical if policy(@event).manage_owner?
    end
end
