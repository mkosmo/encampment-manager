class CreateProfileContacts < ActiveRecord::Migration[8.2]
  def change
    create_table :profile_contacts, id: :uuid do |t|
      t.references :person, type: :uuid, null: false, foreign_key: true, index: { unique: true }
      t.string :email
      t.string :cell_phone
      t.timestamps
    end
  end
end
