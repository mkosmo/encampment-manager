class AddLocalDetailsToPeople < ActiveRecord::Migration[8.2]
  def change
    add_column :people, :local_rank, :string
    add_column :people, :local_unit, :string
    add_reference :people, :local_created_by, type: :uuid, foreign_key: { to_table: :users }
  end
end
