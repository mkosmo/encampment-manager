class CreateActionTextTables < ActiveRecord::Migration[8.2]
  def change
    create_table :action_text_rich_texts, id: :uuid do |t|
      t.string :name, null: false
      t.text :body
      t.references :record, type: :uuid, null: false, polymorphic: true, index: false
      t.timestamps
      t.index %i[record_type record_id name], unique: true, name: "index_action_text_rich_texts_uniqueness"
    end
  end
end
