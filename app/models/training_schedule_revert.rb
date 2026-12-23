# Compare snapshots by content. Published rows have their own IDs, and a schedule
# may contain multiple identical sessions. Keep matching drafts and their IDs.
class TrainingScheduleRevert
  class IncompatibleMode < StandardError; end

  attr_reader :remove, :restore

  def initialize(event, review, dates:, audience:)
    published = event.training_sessions.where(published: true)
    raise ActiveRecord::RecordNotFound unless event.training_published_at && published.exists?

    drafts = review.sessions.select { |row| dates.cover?(row.starts_at.to_date) }
    published = published.where(starts_at: dates.begin.in_time_zone...dates.end.in_time_zone)
    unless audience == "all"
      raise ActiveRecord::RecordNotFound unless review.paths.key?(audience)

      drafts = drafts.select { |row| row.event_organization_id == audience }
      published = published.where(event_organization_id: audience)
    end

    matches = drafts.group_by { |row| content(row) }
    @restore = published.reject { |row| matches[content(row)]&.pop }
    @remove = matches.values.flatten
    if review.mode == "all" && restore.any?(&:event_organization_id)
      raise IncompatibleMode, "Switch the draft to per-organization mode before restoring organization sessions."
    end
  end

  # Called inside the event lock so a validation failure rolls back the whole range.
  def apply!
    remove.each(&:destroy!)
    restore.each do |row|
      draft = row.dup
      draft.published = false
      draft.save!
    end
  end

  private
    def content(row)
      row.attributes.except("id", "published", "created_at", "updated_at", "lock_version")
    end
end
