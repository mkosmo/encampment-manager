require "test_helper"

class SafetyDashboardTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @director = Person.create!(local_name: "Director")
    @user = users(:one)
    @user.update!(person: @director)
    sign_in @user
    wing = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    @event = Event.create!(name: "Camp", organization: wing, activity_director: @director)
    @path = event_safety_dashboard_path(@event)
  end

  test "director can set station and site together or clear them" do
    get @path
    assert_select "input[name='event[metar_station]']", count: 0
    get event_path(@event)
    assert_select "a[href=?]", edit_event_safety_dashboard_path(@event), text: "Weather settings"
    get edit_event_safety_dashboard_path(@event)
    assert_select "input[name='event[metar_station]']"
    patch @path, params: { event: { forecast_days_before: -1, forecast_days_after: 15 } }
    assert_response :unprocessable_content
    patch @path, params: { event: { forecast_days_before: 0, forecast_days_after: 2 } }
    assert_redirected_to @path
    assert_equal [ 0, 2 ], [ @event.reload.forecast_days_before, @event.forecast_days_after ]
    patch @path, params: { event: { metar_station: "ksps", weather_latitude: 34 } }
    assert_response :unprocessable_content
    patch @path, params: { event: { metar_station: "ksps", weather_latitude: 34, weather_longitude: -98 } }
    assert_redirected_to @path
    assert_equal "KSPS", @event.reload.metar_station
    patch @path, params: { event: { metar_station: "", weather_latitude: "", weather_longitude: "" } }
    assert_nil @event.reload.metar_station
  end

  test "only authorized event viewers can read and a revocable grant delegates configuration alone" do
    @event.event_permission_grants.destroy_all
    staff = Person.create!(local_name: "Staff")
    @user.update!(person: staff)
    get forecast_event_safety_dashboard_path(@event)
    assert_response :forbidden
    get conditions_event_safety_dashboard_path(@event)
    assert_response :forbidden
    @event.staff_assignments.create!(person: staff, access_approved: true)
    get @path
    assert_response :success
    assert_select "input[name='event[metar_station]']", count: 0
    get edit_event_safety_dashboard_path(@event)
    assert_response :forbidden
    patch @path, params: { event: { metar_station: "KSPS" } }
    assert_response :forbidden
    grant = @event.event_permission_grants.create!(recipient: "person:#{staff.id}", capability: "manage_safety", coverage: "event")
    get event_path(@event)
    assert_select "a[href=?]", edit_event_safety_dashboard_path(@event)
    get edit_event_safety_dashboard_path(@event)
    assert_response :success
    patch @path, params: { event: { metar_station: "KSPS", name: "Other" } }
    assert_redirected_to @path
    assert_equal "Camp", @event.reload.name
    assert_equal "KSPS", @event.metar_station
    get event_accountability_path(@event)
    assert_response :forbidden
    key = [ "weather-v1", Weather::Report::METAR, { ids: "KSPS", format: "json" } ]
    Weather::Report.cache.write(key, [])
    get @path
    assert_select "button", text: "Refresh weather"
    assert_select "button", text: "Retry METAR"
    post retry_source_event_safety_dashboard_path(@event, source: "unknown")
    assert_response :bad_request
    grant.destroy!
    get @path
    assert_select "button", text: "Refresh weather", count: 0
    assert_select "button", text: "Retry METAR", count: 0
    post retry_source_event_safety_dashboard_path(@event, source: "metar")
    assert_response :forbidden
    post refresh_event_safety_dashboard_path(@event)
    assert_response :forbidden
    Weather::Report.cache.delete(key)
    patch @path, params: { event: { metar_station: "KDFW" } }
    assert_response :forbidden
  end

  test "command screens share conditions and safety shows CAP actions" do
    @event.update!(metar_station: "KSPS")
    key = [ "weather-v1", Weather::Report::METAR, { ids: "KSPS", format: "json" } ]
    row = { "icaoId" => "KSPS", "obsTime" => Time.current.to_i, "temp" => -25, "wspd" => 15,
      "dewp" => -30, "rawOb" => "METAR KSPS 221652Z AUTO 20015KT <script>unexpected</script>" }
    Weather::Report.cache.write(key, [ row ])
    get @path
    assert_response :success
    assert_select "button", text: "Refresh weather"
    assert_select "code", text: row["rawOb"]
    assert_select "code script", count: 0
    assert_select "section[aria-label='Station observation'] dt", count: 4
    assert_select "dd span", text: "15 kt"
    assert_includes response.body, "Keep cadets indoors"
    assert_includes response.body, "preliminary heat index reaches 80°F"
    assert_includes response.body, "50°F or colder with wind above 3 mph"
    [ event_command_dashboard_path(@event), display_event_command_dashboard_path(@event) ].each do |path|
      get path
      assert_select "[data-weather-target=report] span", text: "Wind chill · Extreme"
      assert_select "[data-weather-target=report] dl", count: 0
    end
    alerts_key = [ "weather-v1", Weather::Report::NWS, { point: "33.9800,-98.4900", status: "actual" } ]
    empty = { "type" => "FeatureCollection", "features" => [], "checked_at" => Time.current.to_i }
    Weather::Report.cache.write(alerts_key, empty)
    solar_key = [ "weather-v1", Weather::Report::FORECAST,
      { latitude: 33.98, longitude: -98.49, current: Weather::Report::VARIABLES, timeformat: "unixtime" } ]
    solar = { "time" => Time.current.to_i, "surface_pressure" => 1000, "shortwave_radiation" => 850,
      "diffuse_radiation" => 200, "direct_normal_irradiance" => 800 }
    Weather::Report.cache.write(solar_key, { "current" => solar })
    Weather::Report.cache.write(key, [ row.merge("temp" => 38, "dewp" => 30, "lat" => 33.98, "lon" => -98.49) ])
    get @path
    assert_includes response.body, "Black flag"
    compact = conditions_event_safety_dashboard_path(@event, compact: 1)
    get compact
    assert_select "span", text: "WBGT · Black flag"
    assert_select "span", text: "Heat index · Extreme"
    mild = row.merge("temp" => 15.6, "dewp" => 12, "lat" => 33.98, "lon" => -98.49)
    Weather::Report.cache.write(key, [ mild ])
    get compact
    assert_select "span", text: "OK"
    get @path
    assert_includes response.body, "No active watches"
    assert_includes response.body, "KSPS station"
    Weather::Report.cache.write(alerts_key, nil)
    get compact
    assert_select "span", text: "NWS alerts unavailable"
    assert_select "span", text: "OK", count: 0
    Weather::Report.cache.write(solar_key, nil)
    get compact
    assert_select "span", text: "Incomplete data"
    Weather::Report.cache.write(key, [ mild.merge("obsTime" => 2.hours.ago.to_i) ])
    get compact
    assert_select "span", text: "Unavailable"
    Weather::Report.cache.write(key, [ mild.merge("temp" => 38, "dewp" => 30) ])
    Weather::Report.cache.write(solar_key, { "current" => solar.merge("time" => 31.minutes.ago.to_i) })
    get conditions_event_safety_dashboard_path(@event)
    assert_not_includes response.body, "Black flag"
    assert_includes response.body, "Unavailable"
    assert_includes response.body, "mission-critical"
    assert_includes response.headers["Cache-Control"], "no-store"
  ensure
    Weather::Report.cache.delete(key)
    Weather::Report.cache.delete(solar_key) if solar_key
    Weather::Report.cache.delete(alerts_key) if alerts_key
  end

  test "site alerts survive a missing METAR and expire on cached reads" do
    @event.update!(metar_station: "KSPS", weather_latitude: 33.91234, weather_longitude: -98.5)
    key = [ "weather-v1", Weather::Report::METAR, { ids: "KSPS", format: "json" } ]
    alerts_key = [ "weather-v1", Weather::Report::NWS, { point: "33.9123,-98.5000", status: "actual" } ]
    Weather::Report.cache.write(key, nil)
    props = { "status" => "Actual", "messageType" => "Update", "expires" => 2.minutes.from_now.iso8601,
      "event" => "Tornado Warning", "instruction" => "Seek shelter", "description" => "<script>example</script>" }
    features = [ props.merge("event" => "Wind Advisory"), props.merge("event" => "Flood Watch"), props,
      props.merge("status" => "Test"), props.merge("messageType" => "Cancel"), props.merge("ends" => 1.minute.ago.iso8601),
      props.merge("event" => "Special Weather Statement") ].map { |item| { "properties" => item } }
    Weather::Report.cache.write(alerts_key, { "type" => "FeatureCollection", "features" => features, "checked_at" => Time.current.to_i })
    get @path
    assert_select "article h3", count: 3
    assert_select "article:first-of-type h3", text: "Tornado Warning"
    assert_includes response.body, "Seek shelter"
    assert_not_includes response.body, "<script>example</script>"
    get display_event_command_dashboard_path(@event)
    %w[Warning Watch Advisory].each { |kind| assert_select "span", text: "NWS · 1 #{kind}" }
    assert_not_includes response.body, "Seek shelter"
    travel 3.minutes
    get @path
    assert_includes response.body, "No active watches"
  ensure
    Weather::Report.cache.delete(key)
    Weather::Report.cache.delete(alerts_key)
  end
end
