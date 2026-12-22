class Reports::ShirtsController < Reports::BaseController
  def order
    authorize @event, :shirt_order?
    @report = shirt_report("shirt_order")
    if params[:download] == "1"
      send_data @report.csv, filename: "shirt-order-#{@event.to_param}.csv", type: "text/csv"
    end
  end

  def distribution
    authorize @event, :shirt_distribution?
    @report = shirt_report("shirt_distribution")
    @sheets = @report.sheets(alphabetical: params[:layout_order] == "alphabetical")
  end

  private
    def shirt_report(key)
      Reports::Shirts.new(@event, units: policy(@event).operations.report_units(key))
    end
end
