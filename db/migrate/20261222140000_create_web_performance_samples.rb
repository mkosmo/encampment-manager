class CreateWebPerformanceSamples < ActiveRecord::Migration[8.2]
  def change
    create_table :web_performance_samples, id: :uuid do |t|
      t.datetime :recorded_at, null: false, index: true
      t.string :worker, null: false
      t.integer :seconds, null: false
      t.integer :rss_kib
      t.integer :db_waiting, null: false
      t.jsonb :routes, null: false
    end
  end
end
