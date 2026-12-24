class TrackRoomKeyLosses < ActiveRecord::Migration[8.2]
  def change
    add_column :room_key_loans, :lost_at, :datetime
    remove_index :room_key_loans, :room_key_id, unique: true, where: "returned_at IS NULL", name: "one_open_loan_per_room_key"
    add_index :room_key_loans, :room_key_id, unique: true, where: "returned_at IS NULL AND lost_at IS NULL", name: "one_open_loan_per_room_key"

    create_table :room_key_losses, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.references :room_key, type: :uuid, null: false, foreign_key: true
      t.references :room_key_loan, type: :uuid, foreign_key: true, index: { unique: true }
      t.references :user, type: :uuid, null: false, foreign_key: true
      t.references :found_by, type: :uuid, foreign_key: { to_table: :users }
      t.string :key_label, null: false
      t.datetime :found_at
      t.string :destination
      t.timestamps
      t.index :room_key_id, unique: true, where: "found_at IS NULL", name: "one_unresolved_loss_per_key"
    end
  end
end
