class AddArrivalWindows < ActiveRecord::Migration[8.2]
  def change
    create_table :arrival_windows, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.string :name, null: false
      t.datetime :opened_at
      t.datetime :closed_at
      t.timestamps
      t.index :event_id, unique: true, name: "one_open_arrival_window",
        where: "opened_at IS NOT NULL AND closed_at IS NULL"
      t.index %i[event_id name], unique: true
    end

    add_reference :attendees, :arrival_window, type: :uuid, foreign_key: true
    add_reference :attendees, :arrived_window, type: :uuid, foreign_key: { to_table: :arrival_windows }
    add_column :attendees, :expected_late, :boolean, default: false, null: false
    add_column :attendees, :late_note, :string
    add_column :attendee_movements, :arrival_note, :text
  end
end
