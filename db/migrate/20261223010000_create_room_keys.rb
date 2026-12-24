class CreateRoomKeys < ActiveRecord::Migration[8.2]
  def change
    create_table :room_keys, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.references :dorm_room, type: :uuid, null: false, foreign_key: true
      t.integer :number, null: false
      t.string :tag
      t.timestamps
      t.index %i[dorm_room_id number], unique: true
      t.index "event_id, lower(tag)", unique: true
    end

    create_table :room_key_loans, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.references :room_key, type: :uuid, null: false, foreign_key: true
      t.references :person, type: :uuid, null: false, foreign_key: true
      t.references :user, type: :uuid, null: false, foreign_key: true
      t.references :returned_by, type: :uuid, foreign_key: { to_table: :users }
      t.datetime :returned_at
      t.timestamps
      t.index :room_key_id, unique: true, where: "returned_at IS NULL", name: "one_open_loan_per_room_key"
    end
  end
end
