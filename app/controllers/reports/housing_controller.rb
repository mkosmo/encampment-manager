class Reports::HousingController < Reports::BaseController
  before_action :prepare_report

  def rosters
  end

  def cards
    @format = params[:size].presence_in(Reports::Housing::FORMATS.keys) || "portrait"
    @cards = @report.cards(@format)
  end

  private
    def prepare_report
      authorize @event, :housing?
      @report = Reports::Housing.new(@event, params[:selection].presence, occupied_only: params[:occupied] == "1")
    end
end
