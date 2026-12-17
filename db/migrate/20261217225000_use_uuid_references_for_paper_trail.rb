class UseUuidReferencesForPaperTrail < ActiveRecord::Migration[8.2]
  def up
    # Numeric references cannot be mapped back to the original UUIDs. Never
    # discard historical audit data or fabricate replacement references.
    if connection.select_value(<<~SQL)
      SELECT EXISTS (SELECT 1 FROM versions WHERE transaction_id IS NOT NULL)
          OR EXISTS (SELECT 1 FROM version_associations
                     WHERE version_id IS NOT NULL OR foreign_key_id IS NOT NULL)
    SQL
      raise ActiveRecord::MigrationError, "Reconcile existing numeric PaperTrail references before converting to UUIDs"
    end

    change_column :versions, :transaction_id, :uuid, using: "transaction_id::text::uuid"
    change_column :version_associations, :version_id, :uuid, using: "version_id::text::uuid"
    change_column :version_associations, :foreign_key_id, :uuid, using: "foreign_key_id::text::uuid"
  end

  def down
    change_column :version_associations, :foreign_key_id, :integer, using: "foreign_key_id::text::integer"
    change_column :version_associations, :version_id, :integer, using: "version_id::text::integer"
    change_column :versions, :transaction_id, :bigint, using: "transaction_id::text::bigint"
  end
end
