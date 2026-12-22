module Weather
  class Conditions
    CAP = "https://www.gocivilairpatrol.com/programs/cadets/library/cadet-weather"
    FLAGS = { 78 => "White", 82 => "Green", 85 => "Yellow", 88 => "Red", 90 => "Black" }.freeze
    attr_accessor :alerts
    attr_reader :station, :observed_at, :solar_at, :air, :humidity, :mph, :wbgt, :error, :latitude, :longitude

    def initialize(event, metar, solar = nil, now: Time.current)
      @station = event.metar_station
      return unless station
      unless metar && metar["icaoId"] == station
        @error = "No METAR available for #{station}. Check the station and verify local conditions."
        return
      end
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
      @mph = number(metar["wspd"], 0..250)&.*(1.15077945)
      dew = number(metar["dewp"], -100..temp)
      return unless dew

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

    # NWS wind chill is defined only at or below 50 F and above 3 mph.
    def wind_chill
      return unless air && air <= 50 && mph && mph > 3

      (35.74 + 0.6215 * air + (0.4275 * air - 35.75) * mph**0.16).round(1)
    end

    def cold
      return unless air && mph

      value = wind_chill || air
      return :extreme if value <= -21
      return :high if value < 0
      return :moderate if value <= 20
      :low if value <= 40
    end

    # https://www.wpc.ncep.noaa.gov/html/heatindex_equation.shtml
    def heat_index
      t = air
      h = humidity
      return unless t && h

      simple = (t + 61 + (t - 68) * 1.2 + 0.094 * h) / 2
      return if (simple + t) / 2 < 80

      index = -42.379 + 2.04901523 * t + 10.14333127 * h - 0.22475541 * t * h -
        0.00683783 * t**2 - 0.05481717 * h**2 + 0.00122874 * t**2 * h +
        0.00085282 * t * h**2 - 0.00000199 * t**2 * h**2
      index -= (13 - h) / 4 * Math.sqrt((17 - (t - 95).abs) / 17) if h < 13 && t.between?(80, 112)
      index += (h - 85) / 10 * (87 - t) / 5 if h > 85 && t.between?(80, 87)
      index.round(1)
    end

    def heat
      value = heat_index
      return unless value
      return :extreme if value > 115
      return :high if value >= 103
      return :moderate if value > 90
      :low if value >= 85
    end

    private
      def number(value, range)
        value.to_f if value.is_a?(Numeric) && range.cover?(value)
      end
  end
end
