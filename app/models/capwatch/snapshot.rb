class CAPWATCH::Snapshot < ApplicationRecord
  self.table_name = "capwatch_snapshots"
  self.filter_attributes += [ :archive ]

  def self.replace!(bytes, downloaded_at: nil)
    # All CAPWATCH imports, including the ZIP itself, must bypass PaperTrail and PT-AT.
    PaperTrail.request(enabled: false) do
      transaction(requires_new: true) do
        connection_pool.with_connection do |connection|
          connection.execute("LOCK TABLE capwatch_snapshots IN SHARE ROW EXCLUSIVE MODE")
        end
        counts = CAPWATCH::Archive.new(bytes).load!
        snapshot = first_or_initialize
        snapshot.update!(archive: bytes, counts: counts, downloaded_at: downloaded_at)
        snapshot
      end
    end
  end
end
