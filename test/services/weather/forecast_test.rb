require "test_helper"

class WeatherForecastServiceTest < ActiveSupport::TestCase
  setup do
    @day = Date.new(2026, 12, 27)
    @event = Event.new(start_date: @day, end_date: @day, metar_station: "KSPS",
      forecast_days_before: 1, forecast_days_after: 2)
    @now = Time.utc(2026, 12, 22)
  end

  test "hourly data respects event-local midnight and evaluates each risk independently" do
    rows = { "time" => [ Time.utc(2026, 12, 26, 5), Time.utc(2026, 12, 26, 6),
      Time.utc(2026, 12, 29, 5), Time.utc(2026, 12, 30, 6) ].map(&:to_i),
      "temperature_2m" => [ nil, -12, 38, 22 ], "wind_speed_10m" => [ nil, 5, 3 ],
      "relative_humidity_2m" => [ nil, nil, 80 ], "dew_point_2m" => [ nil, nil, 32 ],
      "surface_pressure" => [ nil, nil, 1000 ], "shortwave_radiation_instant" => [ nil, nil, 850 ],
      "diffuse_radiation_instant" => [ nil, nil, 200 ], "direct_normal_irradiance_instant" => [ nil, nil, 800 ] }
    report = Weather::Forecast.new(@event, now: @now) { { "hourly" => rows, "checked_at" => @now.to_i } }
    assert_equal 2, report.hours.size
    assert_equal "00:00", report.hours.first.chart[:clock]
    assert_includes report.hours.first.risk, "CAP cold"
    assert_nil report.hours.first.wbgt
    assert_includes report.hours.last.risk, "Black WBGT flag"
    assert_includes report.hours.last.risk, "CAP heat"
    assert_nil report.hours.last.rain
    assert_equal 2, report.risks.size
  end

  test "out of range events skip provider calls and missing results cannot imply safety" do
    [ @now - 30.days, @now + 30.days ].each do |now|
      assert Weather::Forecast.new(@event, now: now) { flunk }.error
    end
    assert Weather::Forecast.new(@event, now: @now) { nil }.error
  end
end
