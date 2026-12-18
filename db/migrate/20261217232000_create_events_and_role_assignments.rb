class CreateEventsAndRoleAssignments < ActiveRecord::Migration[8.2]
  def change
    create_table :events, id: :uuid do |t|
      t.string :name, null: false
      t.string :orgid, null: false, index: true
      t.timestamps
    end

    create_table :role_assignments, id: :uuid do |t|
      t.references :person, type: :uuid, null: false
      t.string :role, null: false
      t.string :scope_type, null: false
      t.string :orgid, index: true
      t.references :event, type: :uuid
      t.timestamps

      t.check_constraint <<~SQL, name: "role_assignment_target"
        (scope_type = 'global' AND orgid IS NULL AND event_id IS NULL) OR
        (scope_type = 'organization' AND orgid IS NOT NULL AND event_id IS NULL) OR
        (scope_type = 'event' AND orgid IS NULL AND event_id IS NOT NULL)
      SQL
      t.index [ :person_id, :role, :orgid, :event_id ], unique: true, nulls_not_distinct: true,
        name: "unique_person_role_per_target"
    end
  end
end
