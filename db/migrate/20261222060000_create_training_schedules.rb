class CreateTrainingSchedules < ActiveRecord::Migration[8.2]
  def change
    create_table :training_editions, id: :uuid do |t|
      t.string :name, null: false, index: { unique: true }
      t.jsonb :minimums, null: false
      t.jsonb :lessons, null: false
      t.timestamps
    end
    add_reference :events, :training_edition, type: :uuid, foreign_key: true
    add_column :events, :training_published_at, :datetime
    create_table :training_sessions, id: :uuid do |t|
      t.references :event, type: :uuid, foreign_key: true, null: false, index: false
      t.references :event_organization, type: :uuid, foreign_key: true
      t.boolean :published, null: false, default: false
      t.string :code, null: false
      t.string :title, null: false
      t.string :location
      t.string :uniform
      t.string :instructor
      t.datetime :starts_at, null: false
      t.datetime :ends_at, null: false
      t.integer :credit_minutes
      t.integer :lock_version, null: false, default: 0
      t.timestamps
      t.index %i[event_id published starts_at]
    end
  end
end
