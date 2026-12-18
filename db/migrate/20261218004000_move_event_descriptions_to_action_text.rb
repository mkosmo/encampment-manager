class MoveEventDescriptionsToActionText < ActiveRecord::Migration[8.2]
  def up
    # Copy the existing Trix HTML without creating artificial user edits.
    execute <<~SQL
      INSERT INTO action_text_rich_texts (record_type, record_id, name, body, created_at, updated_at)
      SELECT 'Event', id, 'description', description, created_at, updated_at
      FROM events WHERE description IS NOT NULL
    SQL
    remove_column :events, :description
  end

  def down
    add_column :events, :description, :text
    execute <<~SQL
      UPDATE events SET description = rich.body
      FROM action_text_rich_texts AS rich
      WHERE rich.record_type = 'Event' AND rich.name = 'description' AND rich.record_id = events.id
    SQL
    execute "DELETE FROM action_text_rich_texts WHERE record_type = 'Event' AND name = 'description'"
  end
end
