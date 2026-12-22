class AddEventForecastWindow < ActiveRecord::Migration[8.2]
  def change
    change_table :events do |t|
      t.integer :forecast_days_before, null: false, default: 1
      t.integer :forecast_days_after, null: false, default: 1
    end
  end
end
