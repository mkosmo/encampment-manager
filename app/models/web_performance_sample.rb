class WebPerformanceSample < ApplicationRecord
  def self.prune
    where(recorded_at: ...24.hours.ago).in_batches.delete_all
  end
end
