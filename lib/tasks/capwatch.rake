namespace :capwatch do
  desc "Queue an on-demand CAPWATCH download and refresh"
  task sync: :environment do
    job = CAPWATCH::SyncJob.perform_later(force: true)
    abort "Could not enqueue CAPWATCH sync" unless job

    puts "Queued CAPWATCH sync #{job.job_id}"
  end

  desc "Save the latest successful CAPWATCH ZIP to FILE"
  task dump: :environment do
    bytes = CAPWATCH::Snapshot.first!.archive
    File.open(ENV.fetch("FILE"), "wbx", 0o600) { |file| file.write(bytes) }
  end

  desc "Replace CAPWATCH data from a local ZIP at FILE"
  task load: :environment do
    CAPWATCH::LoadJob.perform_now(File.expand_path(ENV.fetch("FILE")))
  end
end
