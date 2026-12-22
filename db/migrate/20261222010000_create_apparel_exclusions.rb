class CreateApparelExclusions < ActiveRecord::Migration[8.2]
  def change
    create_table :apparel_exclusions, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true, index: false
      t.references :person, type: :uuid, null: false, foreign_key: true
      t.string :item_key, null: false
      t.timestamps
      t.index %i[event_id person_id item_key], unique: true
    end
  end
end
