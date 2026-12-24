class Reports::HousingController < Reports::BaseController
  def rosters
    authorize @event, :dormitory_rosters?
    @report = housing_report("dormitory_rosters", organization_id: params[:organization_id].presence,
      audience: params[:audience].presence || "both", roommates: params[:roommates] != "0",
      show_unavailable: params[:show_unavailable] == "1")
  end

  def cards
    authorize @event, :door_cards?
    @report = housing_report("door_cards")
    @format = params[:size].presence_in(Reports::Housing::FORMATS.keys) || "portrait"
    @cards = @report.cards(@format)
  end

  private
    def housing_report(key, **filters)
      Reports::Housing.new(@event, params[:selection].presence, occupied_only: params[:occupied] == "1",
        show_privileged: policy(@event).privileged_rooms? && params[:show_privileged] != "0",
        visible_rooms: policy(@event).visible_rooms, units: policy(@event).operations.report_units(key), **filters)
    end
end
