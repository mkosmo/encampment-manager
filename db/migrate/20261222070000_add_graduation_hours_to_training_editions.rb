class AddGraduationHoursToTrainingEditions < ActiveRecord::Migration[8.2]
  def change
    add_column :training_editions, :graduation_hours, :integer, null: false, default: 34
  end
end
