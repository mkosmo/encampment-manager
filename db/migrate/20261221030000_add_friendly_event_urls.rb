class AddFriendlyEventUrls < ActiveRecord::Migration[8.2]
  class ExistingEvent < ActiveRecord::Base
    self.table_name = "events"
  end

  class History < ActiveRecord::Base
    self.table_name = "friendly_id_slugs"
  end

  def up
    add_column :events, :slug, :string
    add_column :events, :custom_slug, :string
    add_index :events, :slug, unique: true
    create_table :friendly_id_slugs, id: :uuid do |t|
      t.string :slug, null: false
      t.references :sluggable, polymorphic: true, type: :uuid, null: false
      t.datetime :created_at, null: false
      t.index %i[sluggable_type slug], unique: true
    end

    # Backfill deterministically without running event callbacks or modifying updated_at.
    ExistingEvent.reset_column_information
    used = Set.new
    ExistingEvent.order(:created_at, :id).pluck(:id, :name).each do |id, name|
      base = name.parameterize.first(100).delete_suffix("-").presence || "event"
      base = "event-#{base}" if %w[new edit].include?(base) || base.match?(/\A[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/)
      slug = base
      number = 1
      until used.add?(slug)
        number += 1
        slug = "#{base}-#{number}"
      end
      ExistingEvent.where(id: id).update_all(slug: slug)
      History.create!(sluggable_type: "Event", sluggable_id: id, slug: slug)
    end
    change_column_null :events, :slug, false
  end

  def down
    drop_table :friendly_id_slugs
    remove_column :events, :custom_slug
    remove_column :events, :slug
  end
end
