class WebPerformanceReport
  WINDOWS = { "15 minutes" => 15, "1 hour" => 60, "6 hours" => 360, "24 hours" => 1440 }.freeze
  SORTS = { "Total time" => :total_ms, "Requests" => :requests, "Average" => :average,
    "p50" => :p50, "p90" => :p90, "p95" => :p95, "p99" => :p99,
    "Slowest" => :slowest, "Database" => :database, "Errors" => :errors }.freeze

  class Totals
    LEVELS = [ 50, 90, 95, 99 ].freeze
    attr_reader :requests, :errors, :total_ms, :slowest

    def initialize
      @requests = @errors = @total_ms = @db_ms = @slowest = 0
      @histogram = Hash.new(0)
    end

    def add(row)
      @requests += row.fetch("requests")
      @errors += row.fetch("errors")
      @total_ms += row.fetch("total_ms")
      @db_ms += row.fetch("mean_db_ms") * row.fetch("requests")
      @percentiles = nil
      # JSON keys are strings. Convert distinct ticks only once when ranking.
      @histogram.merge!(row["histogram"]) { |_, count, added| count + added } if row["histogram"]
      @slowest = [ slowest, row.fetch("max_ms") ].max
    end

    # Nearest ranks over the union of requests. Partial coverage would bias the result.
    def percentiles
      @percentiles ||= calculate_percentiles
    end

    def p50 = percentiles[50]
    def p90 = percentiles[90]
    def p95 = percentiles[95]
    def p99 = percentiles[99]

    def average = total_ms.fdiv(requests.nonzero? || 1)
    def database = @db_ms.fdiv(requests.nonzero? || 1)

    private
      def calculate_percentiles
        return {} if requests.zero? || @histogram.values.sum != requests

        results = {}
        cumulative = 0
        @histogram.keys.sort_by!(&:to_i).each do |ticks|
          cumulative += @histogram.fetch(ticks)
          while (level = LEVELS[results.size]) && cumulative * 100 >= level * requests
            results[level] = ticks.to_i / 10.0
          end
          break if results.size == LEVELS.size
        end
        results
      end
  end

  attr_reader :minutes, :worker, :workers, :route, :routes, :sort, :summary, :actions, :processes,
    :timeline, :interval, :now, :latest

  def initialize(params)
    @now = Time.current.utc
    @minutes = params[:minutes].to_s.to_i.presence_in(WINDOWS.values) || 60
    @interval = { 15 => 1, 60 => 2, 360 => 15, 1440 => 60 }.fetch(minutes)
    @sort = SORTS.values.find { |s| s.to_s == params[:sort] } || :total_ms
    scope = WebPerformanceSample.where(recorded_at: (now - minutes.minutes)..now)
    @workers = scope.distinct.order(:worker).pluck(:worker)
    @worker = params[:worker].to_s.presence
    scope = scope.where(worker: worker) if worker
    @route = params[:route].to_s.presence
    @summary = Totals.new
    @actions = {}
    @processes = {}
    @timeline = Array.new(minutes / interval) { Totals.new }
    @routes = Set.new
    scope.find_each(cursor: [ :recorded_at, :id ], batch_size: 100) { |sample| include_sample(sample) }
    @actions = actions.sort_by { |name, stats| [ -(stats.public_send(sort) || -1), name ] }
    @routes = routes.sort
  end

  private
    def include_sample(sample)
      @routes.merge(sample.routes.keys)
      return if route && !sample.routes.key?(route)

      @latest = sample.recorded_at.utc
      process = @processes[sample.worker] ||= { totals: Totals.new, waiting: 0 }
      process[:last] = latest
      process[:rss] = sample.rss_kib
      process[:peak] = [ process[:peak], sample.rss_kib ].compact.max
      process[:waiting] = [ process[:waiting], sample.db_waiting ].max
      index = ((latest - (now - minutes.minutes)) / interval.minutes.to_i).floor
      bucket = timeline.fetch([ index, timeline.size - 1 ].min)
      sample.routes.each do |name, row|
        next if route && route != name

        (@actions[name] ||= Totals.new).add(row)
        summary.add(row)
        bucket.add(row)
        process[:totals].add(row)
      end
    end
end
