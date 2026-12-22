class Reports::StaffDirectoriesController < Reports::BaseController
  def show
    authorize @event, :show?
    @entries = StaffDirectory.new(@event).entries
  end
end
