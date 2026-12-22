class CreateStaffContacts < ActiveRecord::Migration[8.2]
  def change
    create_table :staff_contacts, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true, index: false
      t.references :person, type: :uuid, null: false, foreign_key: true
      t.string :email
      t.string :cell_phone
      t.timestamps
      t.index %i[event_id person_id], unique: true
    end
  end
end
