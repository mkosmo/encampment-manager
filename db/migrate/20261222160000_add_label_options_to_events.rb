class AddLabelOptionsToEvents < ActiveRecord::Migration[8.2]
  def change
    %i[checklist luggage].each do |kind|
      checklist = kind == :checklist
      add_column :events, "#{kind}_matrix_version", :string, null: false, default: checklist ? "14x14" : "16x16"
      add_column :events, "#{kind}_qr_level", :string, null: false, default: "H"
      add_column :events, "#{kind}_square_mm", :integer, null: false, default: checklist ? 13 : 18
      add_column :events, "#{kind}_bar_width_mm", :integer, null: false, default: 44
      add_column :events, "#{kind}_bar_height_mm", :integer, null: false, default: checklist ? 9 : 12
    end
  end
end
