class CAPWATCH::LoadJob < ApplicationJob
  def perform(path)
    CAPWATCH::Snapshot.replace!(File.binread(path, CAPWATCH::Archive::MAX_BYTES + 1))
  end
end
