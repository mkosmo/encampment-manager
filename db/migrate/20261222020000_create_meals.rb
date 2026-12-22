class CreateMeals < ActiveRecord::Migration[8.2]
  def change
    create_table :meals, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.references :user, type: :uuid, null: false, foreign_key: true
      t.string :name, null: false
      t.string :location, null: false
      t.integer :on_site, null: false
      t.integer :guests, null: false, default: 0
      t.datetime :closed_at
      t.timestamps
    end

    create_table :meal_entries, id: :uuid do |t|
      t.references :meal, type: :uuid, null: false, foreign_key: true, index: false
      t.references :user, type: :uuid, null: false, foreign_key: true
      t.references :attendee, type: :uuid, foreign_key: true
      t.uuid :request_id, null: false
      t.integer :quantity, null: false
      t.datetime :voided_at
      t.timestamps
      t.index %i[meal_id attendee_id], unique: true
      t.index %i[meal_id request_id], unique: true
      t.check_constraint "quantity > 0 AND (attendee_id IS NULL OR quantity = 1)"
    end
  end
end
