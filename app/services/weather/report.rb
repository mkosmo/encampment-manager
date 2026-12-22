require "net/http"

module Weather
  class Report
    METAR = "https://aviationweather.gov/api/data/metar"
    NWS = "https://api.weather.gov/alerts/active"
    FORECAST = "https://api.open-meteo.com/v1/forecast"
    VARIABLES = "shortwave_radiation,diffuse_radiation,direct_normal_irradiance,surface_pressure"
    LOCAL_CACHE = ActiveSupport::Cache::MemoryStore.new(size: 2.megabytes)

    def self.cache
      Rails.cache.is_a?(ActiveSupport::Cache::NullStore) ? LOCAL_CACHE : Rails.cache
    end

    def self.for(event)
      new.call(event)
    end

    def call(event, force: false)
      station = event.metar_station
      return Conditions.new(event, nil) unless station

      observations = fetch(METAR, force, ids: station, format: "json")
      metar = Array(observations).select do |row|
        row.is_a?(Hash) && row["icaoId"] == station && row["obsTime"].is_a?(Numeric)
      end.max_by { |row| row["obsTime"] }
      report = temperatures(event, metar, force)
      point = Alerts.point(event.weather_latitude || metar&.dig("lat"), event.weather_longitude || metar&.dig("lon"))
      if point
        data = fetch(NWS, force, point: point, status: "actual")
        report.alerts = Alerts.new(point, data)
      end
      report
    end

    private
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
          # Cache failures too, so an outage cannot trigger a retry per viewer.
          self.class.cache.fetch(key, force: force, expires_at: 5.minutes.from_now) do
            result = request(endpoint, params)
            result["checked_at"] = Time.current.to_i if endpoint == NWS && result.is_a?(Hash)
            result
          end
        end
      end

      def request(endpoint, params)
        uri = URI(endpoint)
        uri.query = URI.encode_www_form(params)
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = true
        http.open_timeout = 2
        http.read_timeout = 3
        http.max_retries = 0
        accept = endpoint == NWS ? "application/geo+json" : "application/json"
        response = http.get(uri.request_uri, "User-Agent" => "EncampmentManager/1.0 safety dashboard", "Accept" => accept)
        JSON.parse(response.body) if response.code == "200"
      rescue JSON::ParserError, SocketError, IOError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError, Net::HTTPBadResponse
        nil
      end
  end
end
