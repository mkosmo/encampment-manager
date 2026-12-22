class PerformanceController < SysopController
  def show
    @report = WebPerformanceReport.new(params)
    render partial: "metrics" if params[:live] == "1"
  end
end
