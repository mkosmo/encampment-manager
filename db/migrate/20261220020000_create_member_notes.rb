class CreateMemberNotes < ActiveRecord::Migration[8.2]
  def change
    create_table :member_notes, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true, index: false
      t.references :person, type: :uuid, null: false, foreign_key: true
      t.references :author, type: :uuid, null: false, foreign_key: { to_table: :users }
      t.string :classification, null: false
      t.text :note_text, null: false
      t.integer :lock_version, null: false, default: 0
      t.timestamps
      t.index %i[event_id person_id created_at]
      t.check_constraint "classification IN ('general', 'senior', 'health_services', 'privileged')"
    end
  end
end
