require "application_system_test_case"

class WeatherForecastTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "forecast lets viewers inspect a risk hour and toggle series" do
    director = Person.create!(local_name: "Director")
    actor = users(:one)
    actor.update!(person: director)
    sign_in actor
    wing = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    day = Date.current + 3
    event = Event.create!(name: "Camp", organization: wing, activity_director: director,
      metar_station: "KXYZ", weather_latitude: 34, weather_longitude: -98, start_date: day, end_date: day)
    key = [ "weather-v1", Weather::Report::FORECAST, Weather::Forecast.params(34, -98) ]
    start = day.in_time_zone(event.meal_time_zone)
    rows = { "time" => 48.times.map { |i| (start + i.hours).to_i },
      "temperature_2m" => [ -12 ] + [ 20 ] * 46 + [ 38 ], "wind_speed_10m" => [ 5 ] * 48,
      "relative_humidity_2m" => [ 80 ] * 48, "dew_point_2m" => [ nil ] * 47 + [ 32 ],
      "surface_pressure" => [ 1000 ] * 48, "shortwave_radiation_instant" => [ 850 ] * 48,
      "diffuse_radiation_instant" => [ 200 ] * 48, "direct_normal_irradiance_instant" => [ 800 ] * 48 }
    Weather::Report.cache.write(key, { "hourly" => rows, "checked_at" => Time.current.to_i })
    metar = [ "weather-v1", Weather::Report::METAR, { ids: "KXYZ", format: "json" } ]
    point = "34.0000,-98.0000"
    alerts = [ "weather-v1", Weather::Report::NWS, { point: point, status: "actual" } ]
    location = [ "weather-v1", "https://api.weather.gov/points/#{point}", {} ]
    outlook = [ "weather-v1", "https://api.weather.gov/gridpoints/OUN/60,28/forecast", {} ]
    Weather::Report.cache.write(metar, [ { "icaoId" => "KXYZ", "temp" => 5, "obsTime" => Time.current.to_i,
      "receiptTime" => Time.current.iso8601 } ])
    Weather::Report.cache.write(alerts, nil)
    Weather::Report.cache.write(location, { "properties" => { "gridId" => "OUN", "gridX" => 60, "gridY" => 28 } })
    period = { "startTime" => start.iso8601, "endTime" => (start + 12.hours).iso8601, "detailedForecast" => "Cold morning" }
    Weather::Report.cache.write(outlook, { "properties" => { "updateTime" => Time.current.iso8601, "periods" => [ period ] } })
    visit event_safety_dashboard_path(event)
    assert_text "KXYZ · METAR"
    cooldown = [ "manual-refresh", *metar ]
    Weather::Report.cache.write(cooldown, true)
    click_button "Retry METAR"
    assert_text "Please wait one minute between retries."
    assert_selector "h1", text: "Safety dashboard"
    assert_text "Observed"
    assert_text "Received by Aviation Weather Center"
    assert_text "Hourly model data retrieved"
    assert_text "NWS local forecast · Updated"
    assert_selector "[data-forecast-target=plots] svg", count: 4
    assert_selector "rect[data-risk=Cold]", count: 1
    assert_selector "rect[data-risk=Heat][height='58']", count: 1
    assert_selector "rect[data-risk=WBGT][height='58']", count: 1
    assert_text "upper half shows the WBGT flag"
    summary = find("summary", text: "Temperature concerns (2)")
    assert_no_selector "button[data-action='forecast#inspectRisk']"
    summary.click
    assert_selector "button[data-action='forecast#inspectRisk']", count: 2
    click_button "CAP cold", exact: false
    assert_equal day.iso8601, find("[data-forecast-target=day]").value
    assert_selector "[data-forecast-target=stamp]", text: "00:00"
    find("[aria-label='Air']").click
    assert_selector "[aria-label='Air'][aria-pressed=false]"
    assert_selector "rect[data-risk=Cold][height='116']", count: 1
    assert_no_selector "rect[data-risk=Heat]"
    find("[data-forecast-target=slider]").send_keys(:right)
    assert_selector "[data-forecast-target=stamp]", text: "01:00"
    summary.click
    assert_no_selector "button[data-action='forecast#inspectRisk']"
  ensure
    [ key, metar, alerts, location, outlook, cooldown ].compact.each { |cache_key| Weather::Report.cache.delete(cache_key) }
  end
end
