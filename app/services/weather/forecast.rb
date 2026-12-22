module Weather
  class Forecast
    SOLAR = %w[shortwave_radiation diffuse_radiation direct_normal_irradiance].freeze
    VARIABLES = (%w[temperature_2m relative_humidity_2m dew_point_2m wind_speed_10m precipitation
      precipitation_probability surface_pressure] + SOLAR.map { |key| "#{key}_instant" }).join(",")
    DAYS = 16
    attr_reader :hourly_requested, :outlook_unavailable, :periods, :updated_at, :hours, :first, :last, :checked_at, :error, :zone

    def self.params(latitude, longitude)
      return unless Alerts.point(latitude, longitude)

      { latitude: latitude.to_f.round(2), longitude: longitude.to_f.round(2), hourly: VARIABLES,
        wind_speed_unit: "ms", precipitation_unit: "inch", forecast_days: DAYS, timeformat: "unixtime", timezone: "auto" }
    end

    def initialize(event, now: Time.current)
      @periods = []
      @hours = []
      @zone = Time.find_zone!(event.meal_time_zone)
      return unavailable("Set event dates to see the forecast.") unless event.start_date && event.end_date
      return unavailable("Configure the weather location first.") unless event.metar_station

      @first = event.start_date - event.forecast_days_before
      @last = event.end_date + event.forecast_days_after
      today = now.in_time_zone(zone).to_date
      return unavailable("The selected dates have passed.") if last < today
      return unavailable("Forecasts are available up to 16 days ahead. Check back closer to the event.") if first >= today + DAYS

      @hourly_requested = true
      response = yield
      rows = response&.fetch("hourly", nil)
      return unavailable unless rows.is_a?(Hash) && rows["time"].is_a?(Array)

      @checked_at = Time.at(response.fetch("checked_at")).in_time_zone(zone)
      rows["time"].each_with_index do |stamp, index|
        time = Time.at(stamp).in_time_zone(zone)
        next if time < now.beginning_of_hour || !time.to_date.between?(first, last)

        @hours << Hour.new(time, rows, index)
      end
      unavailable if hours.none?(&:air)
    rescue ArgumentError, TypeError, KeyError, RangeError
      unavailable
    end

    def add_outlook(properties)
      @outlook_unavailable = true
      return unless properties.is_a?(Hash) && properties["periods"].is_a?(Array)

      @updated_at = Time.iso8601(properties.fetch("updateTime")).in_time_zone(zone)
      @periods = properties["periods"].filter_map do |period|
        next unless period.is_a?(Hash)

        start_time = Time.iso8601(period.fetch("startTime")).in_time_zone(zone)
        end_time = Time.iso8601(period.fetch("endTime")).in_time_zone(zone)
        next if end_time <= Time.current || end_time <= first.in_time_zone(zone) || start_time >= (last + 1).in_time_zone(zone)

        [ start_time, period.fetch("detailedForecast") ]
      end
      @outlook_unavailable = false
    rescue ArgumentError, TypeError, KeyError
      @periods = []
    end

    def risks
      hours.chunk(&:risk).filter_map do |risk, period|
        [ period.first.time, period.last.time, risk ] if risk.present?
      end
    end

    class Hour
      include ThermalIndices
      attr_reader :time, :air, :humidity, :mph, :wbgt, :rain, :chance

      def initialize(time, rows, index)
        @time = time
        read = lambda do |key, range|
          value = rows[key]&.at(index) if rows[key].is_a?(Array)
          value.to_f if value.is_a?(Numeric) && range.cover?(value)
        end
        temp = read.call("temperature_2m", -90..65)
        @air = temp * 1.8 + 32 if temp
        @humidity = read.call("relative_humidity_2m", 0..100)
        wind = read.call("wind_speed_10m", 0..150)
        @mph = wind / 0.44704 if wind
        @rain = read.call("precipitation", 0..100)
        @chance = read.call("precipitation_probability", 0..100)
        return unless temp && wind && temp >= 0

        dew = read.call("dew_point_2m", -100..temp)
        return unless dew

        solar = SOLAR.index_with { |key| read.call("#{key}_instant", 0..1500) }
        solar["surface_pressure"] = read.call("surface_pressure", 500..1100)
        estimate = Wbgt.estimate(temp, dew, wind, solar)
        @wbgt = (estimate * 1.8 + 32).round(1) if estimate
      end

      def risk
        flag = Conditions.flag(wbgt)
        [ ("#{flag} WBGT flag" if flag), ("CAP heat · #{heat}" if heat), ("CAP cold · #{cold}" if cold) ].compact.join(" / ")
      end

      def chart
        { date: time.to_date.iso8601, label: time.strftime("%a %d %b · %H:%M %Z"), tick: time.strftime("%d %b"),
          flag: Conditions.flag(wbgt), heatRisk: heat, coldRisk: cold,
          clock: time.strftime("%H:%M"), risk: risk, air: air&.round(1), humidity: humidity, wind: mph&.round(1),
          rain: rain, chance: chance, chill: wind_chill, heat: heat_index, wbgt: wbgt }
      end
    end

    private
      def unavailable(message = "Hourly forecast unavailable. Check the location and try again later.")
        @error = message
        @hours = []
      end
  end
end
