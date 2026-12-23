require "application_system_test_case"

class LabelPrintTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "live settings and sample labels use the same barcode renderer" do
    director = Person.create!(local_name: "Director")
    director.role_assignments.create!(role: "admin", scope_type: "global")
    user = users(:one)
    user.update!(person: director, otp_secret: User.generate_otp_secret, otp_required_for_login: true)
    sign_in user
    unit = CAPWATCH::Organization.create!(orgid: "115", name: "Example Wing")
    event = Event.create!(name: "Test Camp", activity_director: director, organization: unit)
    other = Event.create!(name: "Winter Camp", activity_director: director, organization: unit,
      checklist_barcode_type: "qrcode", luggage_matrix_version: "18x18")
    visit edit_event_path(event)
    within "[data-controller=barcode-preview]", match: :first do
      [ "Code 39", "Code 93", "Code 128" ].each do |format|
        select format, from: "Sign-in checklist"
        assert_selector "canvas[style*='44mm']"
        assert_no_selector "[role=alert]"
      end
      select "Data Matrix", from: "Sign-in checklist"
      assert_selector "canvas[width='168']"
      select "18x18", from: "Data Matrix grid"
      assert_selector "canvas[width='216']"
      select "QR", from: "Sign-in checklist"
      select "Q", from: "QR error correction"
      assert_selector "canvas[width='252']"
    end
    click_link "Test print"
    assert_selector "canvas[width='192']"
    select other.name, from: "Event settings"
    click_button "Load settings"
    assert_selector "canvas[width='216']"
    assert_selector "canvas[width='252']"
    assert_selector "canvas", count: 2
    assert_print_tabs_close([ "Print test sign-in checklist", "Print test luggage tag" ])
    assert_no_selector "[role=alert]"
  end

  test "both label tabs close after printing and leave the attendee open" do
    director = Person.create!(local_name: "Director")
    user = users(:one)
    user.update!(person: director)
    sign_in user
    unit = CAPWATCH::Organization.create!(orgid: "115", name: "Example Wing")
    event = Event.create!(name: "Test Camp", activity_director: director, organization: unit)
    Accountability::Roster.new(event).freeze!
    path = event_attendee_path(event, event.attendees.sole)
    visit path
    assert_selector "[data-controller='label-print']"

    assert_print_tabs_close([ "Print Sign-In Checklist", "Print Luggage Tags" ])
  end

  private
    def assert_print_tabs_close(labels)
      path = current_url
      # Headless Chrome has no native print dialog. Observe the actual window
      # created by the click and signal dismissal if Chrome doesn't do so.
      page.execute_script <<~JS
        const openTab = window.open.bind(window)
        window.open = (...args) => {
          window.labelTab = openTab(...args)
          return window.labelTab
        }
      JS
      labels.each do |label|
        page.execute_script("window.labelTab = null")
        click_link label
        closed = page.evaluate_async_script <<~JS
          const done = arguments[0]
          const tab = window.labelTab
          if (!tab) return done(false)
          const timer = setInterval(() => {
            if (tab.closed) {
              clearInterval(timer)
              done(true)
            } else if (tab.location.pathname.endsWith("/label") && tab.document.readyState === "complete") {
              tab.dispatchEvent(new Event("afterprint"))
            }
          }, 50)
        JS
        assert closed, label
        assert_equal path, current_url
        assert_equal 1, page.windows.size
      end
    end
end
