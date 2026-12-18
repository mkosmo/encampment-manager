class AddTwoFactorToUsers < ActiveRecord::Migration[8.2]
  def change
    add_column :users, :otp_secret, :text
    add_column :users, :consumed_timestep, :bigint
    add_column :users, :otp_required_for_login, :boolean, default: false, null: false
    add_column :users, :otp_backup_codes, :string, array: true, default: [], null: false
    add_column :users, :otp_session_version, :integer, default: 0, null: false
    add_check_constraint :users, "otp_required_for_login = (otp_secret IS NOT NULL)", name: "users_otp_enrollment"
  end
end
