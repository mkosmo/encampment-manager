class CAPWATCH::SyncJob < ApplicationJob
  def perform(force: false)
    return unless force || Setting.fetch("capwatch.enabled") == "true"

    CAPWATCH::Snapshot.transaction do
      locked = CAPWATCH::Snapshot.connection_pool.with_connection do |connection|
        connection.select_value("SELECT pg_try_advisory_xact_lock(62401751)")
      end
      next unless locked
      next unless force || due?

      CAPWATCH::Snapshot.replace!(CAPWATCH::Download.call, downloaded_at: Time.current)
    end
  end

  private
    def due?
      interval = Integer(Setting.fetch("capwatch.interval_minutes", "1440"), 10)
      raise ArgumentError, "Minimum interval is five minutes" if interval < 5

      last = CAPWATCH::Snapshot.maximum(:downloaded_at)
      last.nil? || last <= interval.minutes.ago
    end
end
