class AddAccountManagement < ActiveRecord::Migration[8.2]
  def change
    add_column :users, :account_state, :string, default: "enabled", null: false
    add_column :users, :password_changed_at, :datetime
    add_index :users, :account_state

    create_table :account_invitations, id: :uuid do |t|
      t.references :person, type: :uuid, null: false, index: { unique: true }
      t.references :inviter, type: :uuid, null: false
      t.string :email, null: false
      t.string :status, null: false
      t.integer :generation, null: false, default: 0
      t.datetime :expires_at, null: false
      t.timestamps
    end
    add_index :capwatch_member_contacts, "lower(btrim(contact))", name: "idx_contact_normalized"
  end
end
