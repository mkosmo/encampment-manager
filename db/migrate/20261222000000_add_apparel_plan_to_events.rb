class AddApparelPlanToEvents < ActiveRecord::Migration[8.2]
  def change
    add_column :events, :apparel_plan, :jsonb, null: false, default: {}
  end
end
