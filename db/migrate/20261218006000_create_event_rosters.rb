class CreateEventRosters < ActiveRecord::Migration[8.2]
  def change
    add_column :events, :registration_zone_experience_id, :string

    create_table :event_organizations, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.references :parent, type: :uuid, foreign_key: { to_table: :event_organizations }
      t.string :name, null: false
      t.boolean :student_assignable, null: false, default: false
      t.timestamps
      t.check_constraint "parent_id <> id", name: "event_organizations_not_self"
    end

    add_reference :staff_assignments, :event_organization, type: :uuid, foreign_key: true

    create_table :students, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.references :person, type: :uuid, null: false, foreign_key: true
      t.references :event_organization, type: :uuid, foreign_key: true
      t.string :registration_id, null: false
      t.string :registration_status, null: false
      t.string :first_name, null: false
      t.string :last_name, null: false
      t.string :grade
      t.string :unit
      t.string :shirt_size
      t.boolean :slotted
      t.text :registration_data, null: false
      t.string :registration_digest, null: false
      t.string :shirt_size_override
      t.timestamps
      t.index %i[event_id person_id], unique: true
      t.index %i[event_id registration_id], unique: true
    end
  end
end
