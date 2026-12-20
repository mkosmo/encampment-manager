class CreateEventPermissions < ActiveRecord::Migration[8.2]
  def change
    create_table :event_departments, id: :uuid do |t|
      t.references :event, type: :uuid, null: false
      t.string :name, null: false
      t.timestamps
    end
    add_index :event_departments, "event_id, lower(name)", unique: true
    add_reference :staff_assignments, :event_department, type: :uuid
    add_column :staff_assignments, :access_approved, :boolean, null: false, default: true

    create_table :event_permission_sets, id: :uuid do |t|
      t.references :event, type: :uuid, null: false
      t.string :name, null: false
      t.timestamps
    end
    add_index :event_permission_sets, "event_id, lower(name)", unique: true

    create_table :event_permission_set_entries, id: :uuid do |t|
      t.references :event_permission_set, type: :uuid, null: false
      t.string :capability, null: false
      t.timestamps
      t.index %i[event_permission_set_id capability], unique: true
    end

    create_table :event_permission_grants, id: :uuid do |t|
      t.references :event, type: :uuid, null: false
      t.references :event_permission_set, type: :uuid
      t.string :capability
      t.string :recipient, null: false
      t.string :coverage, null: false
      t.timestamps
      t.index %i[event_id recipient]
    end

    reversible do |dir|
      dir.up do
        execute <<~SQL
          INSERT INTO event_departments (event_id, name, created_at, updated_at)
          SELECT event_id, min(btrim(department)), now(), now() FROM staff_assignments
          WHERE btrim(department) <> '' GROUP BY event_id, lower(btrim(department))
        SQL
        execute <<~SQL
          UPDATE staff_assignments s SET event_department_id = d.id
          FROM event_departments d WHERE s.event_id = d.event_id AND lower(btrim(s.department)) = lower(d.name)
        SQL
        PaperTrail.request(whodunnit: "migration:20261220000000") do
          Event.find_each { |event| EventPermissionSet.install_defaults!(event) }
        end
      end
    end
  end
end
