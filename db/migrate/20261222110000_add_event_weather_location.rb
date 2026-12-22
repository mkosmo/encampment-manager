class AddEventWeatherLocation < ActiveRecord::Migration[8.2]
  def change
    change_table :events do |t|
      t.string :metar_station, limit: 4
      t.decimal :weather_latitude, precision: 9, scale: 6
      t.decimal :weather_longitude, precision: 9, scale: 6
    end
  end
end
