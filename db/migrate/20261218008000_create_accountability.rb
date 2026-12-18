class CreateAccountability < ActiveRecord::Migration[8.2]
  def change
    add_column :events, :roster_frozen_at, :datetime
    add_column :events, :processing_started_at, :datetime

    create_table :attendees, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.references :person, type: :uuid, null: false, foreign_key: true
      t.string :name, null: false
      t.string :capid
      t.string :assignment, null: false
      t.string :organization
      t.string :home_unit
      t.string :shirt_size
      t.boolean :student, null: false
      t.boolean :cadet, null: false
      t.string :status, null: false, default: "expected"
      t.string :location
      t.datetime :last_seen_at
      t.datetime :return_due_at
      t.datetime :signed_in_at
      t.datetime :signed_out_at
      t.integer :lock_version, null: false, default: 0
      t.timestamps
      t.index %i[event_id person_id], unique: true
      t.index %i[event_id capid], unique: true
      t.index %i[event_id status]
    end

    create_table :attendance_checks, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.references :user, type: :uuid, null: false, foreign_key: true
      t.string :name, null: false
      t.datetime :closed_at
      t.timestamps
      t.index :event_id, unique: true, where: "closed_at IS NULL", name: "one_open_check_per_event"
    end

    create_table :attendance_entries, id: :uuid do |t|
      t.references :attendance_check, type: :uuid, null: false, foreign_key: true
      t.references :attendee, type: :uuid, null: false, foreign_key: true
      t.references :user, type: :uuid, foreign_key: true
      t.string :status, null: false, default: "pending"
      t.datetime :confirmed_at
      t.timestamps
      t.index %i[attendance_check_id attendee_id], unique: true
    end

    create_table :attendee_movements, id: :uuid do |t|
      t.references :attendee, type: :uuid, null: false, foreign_key: true
      t.references :user, type: :uuid, null: false, foreign_key: true
      t.string :action, null: false
      t.string :location, null: false
      t.string :responsible_party
      t.datetime :return_due_at
      t.timestamps
    end

    create_table :equipment_issues, id: :uuid do |t|
      t.references :attendee, type: :uuid, null: false, foreign_key: true
      t.references :user, type: :uuid, null: false, foreign_key: true
      t.references :returned_by, type: :uuid, foreign_key: { to_table: :users }
      t.string :item, null: false
      t.integer :quantity, null: false, default: 1
      t.boolean :returnable, null: false, default: true
      t.datetime :returned_at
      t.timestamps
      t.check_constraint "quantity > 0", name: "positive_equipment_quantity"
    end
  end
end
