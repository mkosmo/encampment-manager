class CAPWATCH::SyncJob < ApplicationJob
  def perform(force: false)
    return unless force || Setting.fetch("capwatch.enabled") == "true"

    CAPWATCH::Snapshot.transaction do
      locked = CAPWATCH::Snapshot.connection_pool.with_connection do |connection|
        connection.select_value("SELECT pg_try_advisory_xact_lock(62401751)")
      end
      next unless locked

      CAPWATCH::Snapshot.replace!(CAPWATCH::Download.call, downloaded_at: Time.current)
    end
  end
end
