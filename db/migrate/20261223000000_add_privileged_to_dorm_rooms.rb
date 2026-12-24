class AddPrivilegedToDormRooms < ActiveRecord::Migration[8.2]
  def change
    add_column :dorm_rooms, :privileged, :boolean, default: false, null: false
  end
end
