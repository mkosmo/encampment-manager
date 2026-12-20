require "application_system_test_case"

class BarcodeCameraTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "live preview paints camera frames and scans a CAPID" do
    director = Person.create!(local_name: "Director")
    user = users(:one)
    user.update!(person: director)
    sign_in user
    unit = CAPWATCH::Organization.create!(orgid: "115", name: "Example Wing")
    event = Event.create!(name: "Test Camp", activity_director: director, organization: unit, roster_frozen_at: Time.current)
    visit event_accountability_path(event)

    # Supply a synthetic camera stream without requesting access to any device.
    page.execute_script <<~JS
      const source = document.createElement("canvas")
      source.width = 480
      source.height = 640
      const context = source.getContext("2d")
      context.fillStyle = "#00ff00"
      const stream = source.captureStream(20)
      const timer = setInterval(() => context.fillRect(0, 0, 480, 640), 50)
      window.camera = { stream, timer, context }
      Object.defineProperty(window, "isSecureContext", { value: true })
      Object.defineProperty(navigator, "mediaDevices", { value: { getUserMedia: async () => stream } })
      document.querySelector("input[name=scan_code]").form.addEventListener("submit", event => event.preventDefault())
    JS
    click_button "Scan with camera"
    assert_selector "dialog[open] canvas[width='480'][height='640']"
    assert_operator page.evaluate_script("document.querySelector('dialog canvas').getContext('2d').getImageData(200, 200, 1, 1).data[1]"), :>, 200

    qr = RQRCode::QRCode.new("123456").as_png(module_px_size: 8).to_data_url
    page.execute_script(<<~JS, qr)
      const barcode = new Image()
      barcode.onload = () => {
        clearInterval(camera.timer)
        camera.context.fillStyle = "white"
        camera.context.fillRect(0, 0, 480, 640)
        camera.timer = setInterval(() => camera.context.drawImage(barcode, 100, 150), 50)
      }
      barcode.src = arguments[0]
    JS
    assert_no_selector "dialog[open]", wait: 8
    page.execute_script("clearInterval(camera.timer)")
    assert_field "scan_code", with: "123456"
    assert_equal "ended", page.evaluate_script("camera.stream.getVideoTracks()[0].readyState")
  end
end
