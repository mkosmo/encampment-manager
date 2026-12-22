require "net/http"

module Weather
  class Report
    METAR = "https://aviationweather.gov/api/data/metar"
    NWS = "https://api.weather.gov/alerts/active"
    FORECAST = "https://api.open-meteo.com/v1/forecast"
    VARIABLES = "shortwave_radiation,diffuse_radiation,direct_normal_irradiance,surface_pressure"
    CURRENT_TTL = 5.minutes
    HOURLY_FORECAST_TTL = 1.hour
    MANUAL_COOLDOWN = 60.seconds
    LOCAL_CACHE = ActiveSupport::Cache::MemoryStore.new(size: 2.megabytes)

    def refresh_limited? = !!@refresh_limited

    def self.cache
      Rails.cache.is_a?(ActiveSupport::Cache::NullStore) ? LOCAL_CACHE : Rails.cache
    end

    def self.for(event)
      new.call(event)
    end

    def call(event, force: false)
      station = event.metar_station
      return Conditions.new(event, nil) unless station

      metar = observation(station, force)
      report = temperatures(event, metar, force)
      point = Alerts.point(event.weather_latitude || metar&.dig("lat"), event.weather_longitude || metar&.dig("lon"))
      if point
        data = fetch(NWS, force, point: point, status: "actual")
        report.alerts = Alerts.new(point, data)
      end
      report
    end

    def forecast(event, force: false)
      point = nil
      forecast = Forecast.new(event) do
        station = observation(event.metar_station, false) unless event.weather_latitude
        lat = event.weather_latitude || station&.dig("lat")
        lon = event.weather_longitude || station&.dig("lon")
        point = Alerts.point(lat, lon)
        fetch(FORECAST, force, Forecast.params(lat, lon)) if point
      end
      if point && forecast.first <= forecast.zone.today + 7
        forecast.add_outlook(outlook(point, force))
      end
      forecast
    end

    private
      def outlook(point, force)
        location = fetch("https://api.weather.gov/points/#{point}", false, {})
        grid = location["properties"] if location.is_a?(Hash)
        return unless grid.is_a?(Hash) && grid["gridId"].to_s.match?(/\A[A-Z]{3}\z/)
        return unless %w[gridX gridY].all? { |key| grid[key].is_a?(Integer) }

        path = "#{grid["gridId"]}/#{grid["gridX"]},#{grid["gridY"]}"
        data = fetch("https://api.weather.gov/gridpoints/#{path}/forecast", force, {})
        data["properties"] if data.is_a?(Hash)
      end

      def observation(station, force)
        observations = fetch(METAR, force, ids: station, format: "json")
        Array(observations).select do |row|
          row.is_a?(Hash) && row["icaoId"] == station && row["obsTime"].is_a?(Numeric)
        end.max_by { |row| row["obsTime"] }
      end

      def temperatures(event, metar, force)
        report = Conditions.new(event, metar)
        return report if report.error || !report.humidity || !report.mph || report.air < 32
        return report unless report.latitude.is_a?(Numeric) && report.latitude.between?(-90, 90)
        return report unless report.longitude.is_a?(Numeric) && report.longitude.between?(-180, 180)

        # A coarse grid is sufficient for radiation. Do not send event identifiers.
        data = fetch(FORECAST, force, latitude: report.latitude.to_f.round(2), longitude: report.longitude.to_f.round(2),
          current: VARIABLES, timeformat: "unixtime")
        return report unless data.is_a?(Hash) && data["current"].is_a?(Hash)

        Conditions.new(event, metar, data["current"])
      end

      def fetch(endpoint, force, params)
        key = [ "weather-v1", endpoint, params ]
        # Serialize cache checks across workers sharing a station or solar grid point.
        lock_id = Digest::SHA256.digest(key.to_json).unpack1("q>")
        ApplicationRecord.transaction do
          ApplicationRecord.connection_pool.with_connection do |connection|
            connection.select_value("SELECT pg_advisory_xact_lock($1::bigint)::text", "Weather lock", [ lock_id ])
          end
          # Share the manual cooldown by upstream request, even across events and operators.
          cache = self.class.cache
          cooldown = [ "manual-refresh", *key ]
          if force && cache.exist?(cooldown)
            @refresh_limited = true
            next cache.read(key)
          end

          ttl = params[:hourly] ? HOURLY_FORECAST_TTL : CURRENT_TTL
          cache.fetch(key, force: force, expires_at: ttl.from_now) do
            result = request(endpoint, params)
            result["checked_at"] = Time.current.to_i if (endpoint == NWS || params[:hourly]) && result.is_a?(Hash)
            # Failed manual attempts also count, so an outage cannot trigger rapid retries.
            cache.write(cooldown, true, expires_in: MANUAL_COOLDOWN) if force
            result
          end
        end
      end

      def request(endpoint, params)
        uri = URI(endpoint)
        uri.query = URI.encode_www_form(params) unless params.empty?
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = true
        http.open_timeout = 2
        http.read_timeout = 3
        http.max_retries = 0
        accept = uri.host == "api.weather.gov" ? "application/geo+json" : "application/json"
        response = http.get(uri.request_uri, "User-Agent" => "EncampmentManager/1.0 safety dashboard", "Accept" => accept)
        return unless response.code == "200"

        JSON.parse(response.body)
      rescue JSON::ParserError, SocketError, IOError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError, Net::HTTPBadResponse
        nil
      end
  end
end
