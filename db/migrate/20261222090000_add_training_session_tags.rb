class AddTrainingSessionTags < ActiveRecord::Migration[8.2]
  def up
    add_column :training_sessions, :additional_codes, :string, array: true, default: [], null: false

    # Existing events can already be pinned to the original baseline.
    { "A8" => "Cyber domain", "A9" => "Space domain" }.each do |code, title|
      lesson = { code: code, title: title, block: "A", category: "Explore", minutes: "30", maximum: "45", rule: "once" }
      execute <<~SQL
        UPDATE training_editions SET lessons = lessons || #{connection.quote([ lesson ].to_json)}::jsonb
        WHERE name = 'CAPP 60-70 · February 2026'
          AND NOT lessons @> #{connection.quote([ { code: code } ].to_json)}::jsonb
      SQL
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Removing tags would discard scheduled activities"
  end
end
