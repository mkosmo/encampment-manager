class CreatePeopleAndFederationMappings < ActiveRecord::Migration[8.2]
  def change
    create_table :people, id: :uuid do |t|
      t.string :capid, index: { unique: true }
      t.string :local_name
      t.timestamps
    end

    add_reference :users, :person, type: :uuid, index: { unique: true }

    create_table :federation_mappings, id: :uuid do |t|
      t.references :person, type: :uuid, null: false
      t.string :issuer, null: false
      t.string :subject, null: false
      t.timestamps
      t.index [ :issuer, :subject ], unique: true
    end
  end
end
