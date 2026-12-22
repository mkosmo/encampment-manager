require "test_helper"

class WeatherReportTest < ActiveSupport::TestCase
  test "events share one station check every five minutes even after failure or manual refresh" do
    station = "KXYZ"
    key = [ "weather-v1", Weather::Report::METAR, { ids: station, format: "json" } ]
    event = Event.new(metar_station: station)
    other = Event.new(metar_station: station)
    calls = []
    report = Weather::Report.new
    report.define_singleton_method(:request) do |endpoint, params|
      calls << params[:ids]
      next nil if calls.one?

      [ { "icaoId" => params[:ids], "temp" => -5, "obsTime" => Time.current.to_i } ]
    end

    freeze_time
    assert report.call(event).error
    travel 299.seconds
    assert report.call(other).error
    assert_equal [ station ], calls
    travel 1.second
    assert_nil report.call(event).error
    assert_equal 2, calls.size
    travel 1.minute
    assert_nil report.call(other, force: true).error
    assert_equal 3, calls.size
    travel 59.seconds
    second = Weather::Report.new
    second.define_singleton_method(:request) { |*| raise "Duplicate station request" }
    assert_nil second.call(event, force: true).error
    assert second.refresh_limited?
    travel 1.second
    assert_nil report.call(event, force: true).error
    assert_equal 4, calls.size
    travel 4.minutes
    assert_nil report.call(event).error
    assert_equal 4, calls.size
  ensure
    clear_weather_cache(key)
  end

  test "hourly forecasts share an hour cache and a minute manual cooldown by location" do
    freeze_time
    event = Event.new(metar_station: "KSPS", weather_latitude: 33.98, weather_longitude: -98.49,
      start_date: Date.current + 10, end_date: Date.current + 11)
    other = event.dup
    other.metar_station = "KXYZ"
    key = [ "weather-v1", Weather::Report::FORECAST, Weather::Forecast.params(33.98, -98.49) ]
    calls = []
    fetch = lambda do |target, force: false|
      report = Weather::Report.new
      report.define_singleton_method(:request) do |endpoint, params|
        calls << endpoint
        { "hourly" => { "time" => [ 10.days.from_now.to_i ], "temperature_2m" => [ 25 ] } }
      end
      result = report.forecast(target, force: force)
      assert_nil result.error
      report
    end

    fetch.call(event)
    travel 3599.seconds
    fetch.call(other)
    assert_equal 1, calls.size
    travel 1.second
    fetch.call(other)
    assert_equal 2, calls.size
    travel 5.minutes
    assert_not fetch.call(event, force: true).refresh_limited?
    travel 59.seconds
    assert fetch.call(other, force: true).refresh_limited?
    assert_equal 3, calls.size
    travel 1.second
    assert_not fetch.call(other, force: true).refresh_limited?
    travel 59.minutes
    fetch.call(event)
    assert_equal 4, calls.size
  ensure
    clear_weather_cache(key)
  end

  private
    def clear_weather_cache(key)
      Weather::Report.cache.delete(key)
      Weather::Report.cache.delete([ "manual-refresh", *key ])
    end
end
