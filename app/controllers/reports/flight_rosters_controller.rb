class Reports::FlightRostersController < Reports::BaseController
  def show
    authorize @event, :flight_rosters?
    @report = Reports::FlightRoster.new(@event, policy(@event), params.permit(:organization_id, :signed_in, :dorms))
    @printed_at = Time.current.utc
  end
end
