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
    travel 4.minutes
    assert_nil report.call(event).error
    assert_equal 3, calls.size
  ensure
    Weather::Report.cache.delete(key)
  end
end
