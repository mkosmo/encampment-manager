class ApparelPlansController < ApplicationController
  before_action :load_plan

  def edit
    @items = params[:preset] == "flight" ? ApparelPlan::FLIGHT_KIT : @plan.items
  end

  def update
    input = params.require(:plan).permit(items: %i[key name by_color students flight_staff staff],
      colors: @plan.flights.keys, assignments: @plan.staff.keys)
    if @plan.save(input.to_h)
      redirect_to event_path(@event), notice: "Apparel plan saved.", status: :see_other
    else
      @items = @plan.items
      render :edit, status: :unprocessable_content
    end
  end

  private
    def load_plan
      response.headers["Cache-Control"] = "no-store"
      @event = Event.friendly.find(params[:event_id])
      authorize @event, :manage_roster?
      @plan = ApparelPlan.new(@event)
    end
end
