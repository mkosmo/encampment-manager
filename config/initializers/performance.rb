# Per-worker summaries. Never log URLs, parameters, identifiers or request bodies.
if Rails.env.production?
  lock = Mutex.new
  samples = {}
  worker = nil
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  ActiveSupport::Notifications.monotonic_subscribe("process_action.action_controller") do |_, from, to, _, payload|
    next if payload[:controller] == "PerformanceController"

    route = "#{payload[:controller]}##{payload[:action]}"
    batch = lock.synchronize do
      row = samples[route] ||= { durations: [], db_ms: 0.0, errors: 0 }
      row[:durations] << ((to - from) * 10_000).round # integer tenths of a millisecond
      row[:db_ms] += payload[:db_runtime].to_f
      row[:errors] += 1 if payload[:status].to_i >= 500 || payload[:exception] && !payload[:status]
      if to - started >= 60
        worker ||= "#{Process.pid} · #{SecureRandom.hex(4)}"
        elapsed = to - started
        started = to
        previous = samples
        samples = {}
        [ elapsed, previous ]
      end
    end
    next unless batch

    elapsed, routes = batch
    metrics = routes.transform_values do |row|
      times = row[:durations].sort
      { requests: times.size, total_ms: times.sum / 10.0, histogram: times.tally,
        p95_ms: times[(95 * times.size - 1) / 100] / 10.0, max_ms: times.last / 10.0,
        mean_db_ms: (row[:db_ms] / times.size).round(1), errors: row[:errors] }
    end
    rss = File.read("/proc/self/status")[/^VmRSS:\s+(\d+)/, 1].to_i if File.readable?("/proc/self/status")
    data = { seconds: elapsed.round, rss_kib: rss, db_waiting: ActiveRecord::Base.connection_pool.stat[:waiting],
      routes: metrics, worker: worker, recorded_at: Time.current }
    summaries = metrics.transform_values { |row| row.except(:histogram) }
    Rails.logger.info(data.merge(routes: summaries, metric: "web_performance", pid: Process.pid).to_json)
    WebPerformanceSample.create!(data)
  rescue StandardError => error
    Rails.logger.warn("Performance metrics unavailable (#{error.class})")
  end
end
