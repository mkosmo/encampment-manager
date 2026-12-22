class Reports::CatalogController < Reports::BaseController
  def show
    authorize @event, :reports?
  end
end
