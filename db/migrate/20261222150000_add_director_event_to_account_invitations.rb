class AddDirectorEventToAccountInvitations < ActiveRecord::Migration[8.2]
  def change
    add_column :account_invitations, :director_event_id, :uuid
  end
end
