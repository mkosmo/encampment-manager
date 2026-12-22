require "test_helper"

class WeatherConditionsTest < ActiveSupport::TestCase
  setup do
    @event = Event.new(metar_station: "KDFW")
    @row = { "icaoId" => "KDFW", "temp" => 32.2, "dewp" => 26, "wspd" => 6, "obsTime" => Time.current.to_i }
    @solar = { "time" => Time.current.to_i, "surface_pressure" => 1000,
      "shortwave_radiation" => 800, "diffuse_radiation" => 150, "direct_normal_irradiance" => 750 }
  end

  test "each DoD threshold changes the flag" do
    assert_nil Weather::Conditions.flag(77.9)
    assert_equal %w[White Green Yellow Red Black], [ 78, 82, 85, 88, 90 ].map { |v| Weather::Conditions.flag(v) }
  end

  test "radiation changes WBGT independently of heat index" do
    sun = Weather::Conditions.new(@event, @row, @solar)
    shade = Weather::Conditions.new(@event, @row, @solar.merge(
      "shortwave_radiation" => 0, "diffuse_radiation" => 0, "direct_normal_irradiance" => 0))
    assert_in_delta 106, sun.heat_index, 2
    assert_equal :high, sun.heat
    assert_nil sun.wind_chill
    assert_operator sun.wbgt, :>, shade.wbgt
    assert_in_delta 88, sun.wbgt, 4
    assert_equal sun.heat_index, shade.heat_index
  end

  test "wind chill and light wind thresholds" do
    report = Weather::Conditions.new(@event, @row.merge("temp" => -17.78, "wspd" => 13))
    assert_in_delta(-19, report.wind_chill, 1)
    assert_equal :high, report.cold
    [ [ 40, :low ], [ 20, :moderate ], [ 0, :moderate ], [ -21, :extreme ] ].each do |f, risk|
      calm = Weather::Conditions.new(@event, @row.merge("temp" => (f - 32) / 1.8, "wspd" => 0))
      assert_nil calm.wind_chill
      assert_equal risk, calm.cold
    end
  end

  test "unavailable or stale data never gives a live flag" do
    [ nil, @row.merge("icaoId" => "KSPS"), @row.merge("obsTime" => 91.minutes.ago.to_i) ].each do |row|
      result = Weather::Conditions.new(@event, row, @solar)
      assert result.error
      assert_nil result.heat
      assert_nil result.wbgt
    end
    [ nil, @solar.merge("time" => 31.minutes.ago.to_i), @solar.except("surface_pressure") ].each do |solar|
      result = Weather::Conditions.new(@event, @row, solar)
      assert_nil result.wbgt
      assert_equal :high, result.heat
    end
  end
end
