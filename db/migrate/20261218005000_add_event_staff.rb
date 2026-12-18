class AddEventStaff < ActiveRecord::Migration[8.2]
  def change
    add_reference :events, :activity_director, type: :uuid, foreign_key: { to_table: :people }
    # Legacy events need a real director selected on their next edit.
    add_check_constraint :events, "activity_director_id IS NOT NULL",
      name: "events_require_activity_director", validate: false

    create_table :staff_assignments, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.references :person, type: :uuid, null: false, foreign_key: true
      t.references :manager, type: :uuid, foreign_key: { to_table: :staff_assignments }
      t.string :title
      t.string :department
      t.timestamps
      t.check_constraint "manager_id <> id", name: "staff_cannot_manage_self"
    end
  end
end
