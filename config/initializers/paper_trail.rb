PaperTrail.config.track_associations = true

# PaperTrail uses the Active Record safe YAML loader to reify event dates and timestamps.
ActiveSupport.on_load(:active_record) do
  ActiveRecord.yaml_column_permitted_classes |= [ Date, Time, ActiveSupport::TimeZone, ActiveSupport::TimeWithZone ]
end

ActiveSupport.on_load(:action_text_rich_text) do
  has_paper_trail
end
