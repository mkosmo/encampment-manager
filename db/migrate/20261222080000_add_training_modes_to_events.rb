class AddTrainingModesToEvents < ActiveRecord::Migration[8.2]
  def change
    add_column :events, :training_mode, :string, null: false, default: "organization"
    add_column :events, :published_training_mode, :string, null: false, default: "organization"
  end
end
