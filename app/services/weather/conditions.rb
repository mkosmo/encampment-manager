module Weather
  class Conditions
    include ThermalIndices

    CAP = "https://www.gocivilairpatrol.com/programs/cadets/library/cadet-weather"
    FLAGS = { 78 => "White", 82 => "Green", 85 => "Yellow", 88 => "Red", 90 => "Black" }.freeze
    attr_accessor :alerts
    attr_reader :station, :raw_metar, :dew_point, :wind_knots, :received_at, :observed_at, :solar_at, :air, :humidity, :mph, :wbgt, :error, :latitude, :longitude

    def initialize(event, metar, solar = nil, now: Time.current)
      @station = event.metar_station
      return unless station
      unless metar && metar["icaoId"] == station
        @error = "No METAR available for #{station}. Check the station and verify local conditions."
        return
      end
      @received_at = receipt_time(metar["receiptTime"])
      @observed_at = Time.at(metar.fetch("obsTime")).utc
      unless observed_at.between?(now - 90.minutes, now + 5.minutes)
        @error = "METAR outside the 90-minute observation window. Verify conditions locally."
        return
      end

      @latitude = event.weather_latitude || metar["lat"]
      @longitude = event.weather_longitude || metar["lon"]
      temp = number(metar["temp"], -90..65)
      raise ArgumentError unless temp

      @air = temp * 1.8 + 32
      @raw_metar = metar["rawOb"].presence if metar["rawOb"].is_a?(String)
      @wind_knots = number(metar["wspd"], 0..250)
      @mph = wind_knots * 1.15077945 if wind_knots
      dew = number(metar["dewp"], -100..temp)
      return unless dew

      @dew_point = dew * 1.8 + 32
      @humidity = 100 * Wbgt.vapor(dew) / Wbgt.vapor(temp)
      return unless solar && mph && number(solar["time"], 0..4_000_000_000)

      @solar_at = Time.at(solar["time"]).utc
      return unless solar_at.between?(now - 30.minutes, now + 5.minutes)

      estimate = Wbgt.estimate(temp, dew, mph * 0.44704, solar)
      @wbgt = (estimate * 1.8 + 32).round(1) if estimate
    rescue KeyError, TypeError, ArgumentError, RangeError
      @error = "Invalid weather data. Verify conditions locally."
    end

    def self.flag(value)
      FLAGS.select { |threshold, _| value >= threshold }.values.last if value
    end

    private
      def receipt_time(value)
        Time.iso8601(value).utc if value.is_a?(String)
      rescue ArgumentError
        nil
      end

      def number(value, range)
        value.to_f if value.is_a?(Numeric) && range.cover?(value)
      end
  end
end
