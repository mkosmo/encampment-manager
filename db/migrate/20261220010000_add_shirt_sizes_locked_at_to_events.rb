class AddShirtSizesLockedAtToEvents < ActiveRecord::Migration[8.2]
  def change
    add_column :events, :shirt_sizes_locked_at, :datetime
  end
end
