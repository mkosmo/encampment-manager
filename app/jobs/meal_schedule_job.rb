class MealScheduleJob < ApplicationJob
  def perform
    PaperTrail.request(whodunnit: "meal-scheduler") do
      ScheduledMeal.due(Time.current).find_each do |schedule|
        schedule.advance!
      rescue ActiveRecord::RecordNotFound
        # A manager cancelled this pending meal while the job waited for the lock.
        raise if ScheduledMeal.exists?(schedule.id)
      end
    end
  end
end
