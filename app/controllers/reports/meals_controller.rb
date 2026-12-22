class Reports::MealsController < Reports::BaseController
  def show
    authorize @event, :meal_headcounts?
    @meals = @event.meals.order(:created_at)
    @counts = MealEntry.counted.where(meal: @event.meals).group(:meal_id)
      .pluck(:meal_id, Arel.sql("SUM(quantity)"), Arel.sql("COUNT(attendee_id)"))
      .to_h { |id, total, named| [ id, [ total, named ] ] }
  end
end
