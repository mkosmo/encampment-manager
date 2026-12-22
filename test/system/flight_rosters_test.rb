require "application_system_test_case"

class FlightRostersBrowserTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  setup do
    director = Person.create!(local_name: "Director")
    user = users(:one)
    user.update!(person: director)
    sign_in user
    unit = CAPWATCH::Organization.create!(orgid: "115", name: "Test Wing")
    event = Event.create!(name: "Winter Encampment", activity_director: director, organization: unit)
    %w[Alpha Bravo].each do |name|
      flight = event.event_organizations.create!(name: name, student_assignable: true)
      event.staff_assignments.create!(person: Person.create!(local_name: "Leader #{name}"), event_organization: flight)
    end
    @event = event
  end

  test "preview filters flights and toggles dorm columns" do
    visit event_path(@event)
    click_link "Reports"
    click_link "Flight rosters"
    assert_selector ".flight-sheet", count: 2
    assert_text "Dorm"
    select "Bravo", from: "Flight or parent organization"
    uncheck "Dorm assignments"
    click_button "Preview"
    assert_selector ".flight-sheet", count: 1
    assert_no_text "Leader Alpha"
    assert_text "Leader Bravo"
    assert_no_selector ".flight-sheet th", text: "Dorm"
  end

  test "duplex adds a blank back only when the next flight would start on an even page" do
    charlie = @event.event_organizations.create!(name: "Charlie", student_assignable: true)
    @event.staff_assignments.create!(person: Person.create!(local_name: "Leader Charlie"), event_organization: charlie)
    alpha = @event.event_organizations.find_by!(name: "Alpha")
    40.times do |i|
      @event.students.create!(person: Person.create!(capid: (800001 + i).to_s), registration_id: i.to_s,
        registration_status: "Slotted", event_organization: alpha, grade: "C/Amn", first_name: "Alex",
        last_name: "Example #{i}", registration_data: "{}", registration_digest: "sample")
    end

    visit event_reports_flight_rosters_path(@event)
    check "Duplex spacing"
    click_button "Preview"
    assert_checked_field "Duplex spacing"
    page.execute_script("window.dispatchEvent(new Event('beforeprint'))")
    assert_selector ".flight-pages > *", count: 5, visible: :all
    assert_equal [ "Alpha", "Alpha", "Bravo", nil, "Charlie" ],
      page.evaluate_script("Array.from(document.querySelectorAll('.flight-pages > *'), el => el.querySelector('h2')?.textContent)")
    assert_selector ".flight-pages tbody tr", count: 43, visible: :all
    assert_selector ".flight-pages .disclosure", count: 4, visible: :all
    page.execute_script("window.dispatchEvent(new Event('afterprint'))")
    uncheck "Duplex spacing"
    page.execute_script("window.dispatchEvent(new Event('beforeprint'))")
    assert_no_selector ".flight-pages", visible: :all
    assert_selector ".flight-sheet", count: 3
  end
end
