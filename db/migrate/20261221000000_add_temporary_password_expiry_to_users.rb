class AddTemporaryPasswordExpiryToUsers < ActiveRecord::Migration[8.2]
  def change
    add_column :users, :temporary_password_expires_at, :datetime
  end
end
