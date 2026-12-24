class CreateBedExemptions < ActiveRecord::Migration[8.2]
  def change
    create_table :bed_exemptions, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.references :person, type: :uuid, null: false, foreign_key: true
      t.timestamps
      t.index %i[event_id person_id], unique: true
    end
  end
end
