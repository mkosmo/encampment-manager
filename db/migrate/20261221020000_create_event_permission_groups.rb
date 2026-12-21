class CreateEventPermissionGroups < ActiveRecord::Migration[8.2]
  def change
    create_table :event_permission_groups, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.string :name, null: false, limit: 100
      t.text :description
      t.timestamps
    end
    add_index :event_permission_groups, "event_id, lower(name)", unique: true

    create_table :event_permission_group_memberships, id: :uuid do |t|
      t.references :event_permission_group, type: :uuid, null: false, foreign_key: true, index: false
      t.references :person, type: :uuid, null: false, foreign_key: true
      t.timestamps
      t.index %i[event_permission_group_id person_id], unique: true
    end
  end
end
