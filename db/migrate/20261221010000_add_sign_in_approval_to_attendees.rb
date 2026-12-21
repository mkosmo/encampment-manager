class AddSignInApprovalToAttendees < ActiveRecord::Migration[8.2]
  def change
    add_reference :attendees, :sign_in_approved_by, type: :uuid, foreign_key: { to_table: :users }
    add_column :attendees, :sign_in_approval_reason, :string, limit: 150
  end
end
