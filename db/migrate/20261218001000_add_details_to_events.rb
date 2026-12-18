class AddDetailsToEvents < ActiveRecord::Migration[8.2]
  def change
    add_column :events, :start_date, :date
    add_column :events, :end_date, :date
    add_column :events, :description, :text
    add_column :events, :registration_zone_url, :text

    add_check_constraint :events, <<~SQL, name: "events_valid_dates"
      (start_date IS NULL AND end_date IS NULL) OR
      (start_date IS NOT NULL AND end_date IS NOT NULL AND end_date >= start_date)
    SQL
  end
end
