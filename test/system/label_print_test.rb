require "application_system_test_case"

class LabelPrintTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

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

    # Headless Chrome has no native print dialog. Observe the actual window
    # created by the click and signal dismissal if Chrome doesn't do so.
    page.execute_script <<~JS
      const openTab = window.open.bind(window)
      window.open = (...args) => {
        window.labelTab = openTab(...args)
        return window.labelTab
      }
    JS
    [ "Print Sign-In Checklist", "Print Luggage Tags" ].each do |label|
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
      assert_current_path path
      assert_equal 1, page.windows.size
    end
  end
end
