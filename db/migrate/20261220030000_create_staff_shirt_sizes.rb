class CreateStaffShirtSizes < ActiveRecord::Migration[8.2]
  def change
    create_table :staff_shirt_sizes, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true, index: false
      t.references :person, type: :uuid, null: false, foreign_key: true
      t.string :size, null: false
      t.timestamps
      t.index %i[event_id person_id], unique: true
    end
  end
end
