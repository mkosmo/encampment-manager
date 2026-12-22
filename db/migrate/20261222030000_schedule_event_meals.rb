class ScheduleEventMeals < ActiveRecord::Migration[8.2]
  def change
    add_column :events, :meal_names, :string, array: true, null: false, default: %w[Breakfast Lunch Dinner]
    add_column :events, :meal_locations, :string, array: true, null: false, default: []
    add_column :events, :meal_time_zone, :string, null: false, default: "Central Time (US & Canada)"

    create_table :scheduled_meals, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.references :user, type: :uuid, null: false, foreign_key: true
      t.references :meal, type: :uuid, foreign_key: true, index: { unique: true }
      t.string :name, null: false
      t.string :location, null: false
      t.integer :guests, null: false, default: 0
      t.datetime :starts_at, null: false
      t.datetime :ends_at, null: false
      t.datetime :finished_at
      t.timestamps
      t.index :starts_at, where: "meal_id IS NULL"
      t.index :ends_at, where: "meal_id IS NOT NULL AND finished_at IS NULL"
    end
  end
end
