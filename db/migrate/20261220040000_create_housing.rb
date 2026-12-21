class CreateHousing < ActiveRecord::Migration[8.2]
  def change
    create_table :dorm_buildings, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.string :name, null: false
      t.timestamps
      t.index "event_id, lower(name)", unique: true
    end

    create_table :dorm_rooms, id: :uuid do |t|
      t.references :dorm_building, type: :uuid, null: false, foreign_key: true
      t.string :name, null: false
      t.string :suite
      t.string :status, null: false, default: "available"
      t.timestamps
      t.index "dorm_building_id, lower(name)", unique: true
    end

    create_table :dorm_beds, id: :uuid do |t|
      t.references :dorm_room, type: :uuid, null: false, foreign_key: true
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.references :person, type: :uuid, foreign_key: true
      t.integer :number, null: false
      t.timestamps
      t.index %i[dorm_room_id number], unique: true
      t.index %i[event_id person_id], unique: true
    end
  end
end
