require "test_helper"

class FlightRostersTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @actor = Person.create!(local_name: "Director")
    user = users(:one)
    user.update!(person: @actor, otp_secret: User.generate_otp_secret, otp_required_for_login: true)
    sign_in user
    unit = CAPWATCH::Organization.create!(orgid: "100", name: "Test Wing")
    @event = Event.create!(name: "Summer", organization: unit, activity_director: @actor)
    @squadron = @event.event_organizations.create!(name: "First Squadron")
    @alpha = @event.event_organizations.create!(name: "Alpha", parent: @squadron, student_assignable: true)
    @bravo = @event.event_organizations.create!(name: "Bravo", student_assignable: true)
    @lead = Person.create!(local_name: "Lee Jones", local_rank: "C/Capt")
    @event.staff_assignments.create!(person: @lead, event_organization: @alpha, title: "Commander")
    @student = register("001", "Adams", @alpha)
    register("002", "Smith", @bravo)
    @room = @event.dorm_buildings.create!(name: "North").dorm_rooms.build
    @room.configure!({ name: "101" }, 2)
    @room.dorm_beds.first.update!(person: @student.person)
    @room.dorm_beds.last.update!(person: @lead)
    @path = event_reports_flight_rosters_path(@event)
  end

  test "flight rosters preserve names but omit privileged assignments without the individual grant" do
    @room.update!(privileged: true)
    @event.update!(activity_director: @lead)
    @event.staff_assignments.create!(person: @actor, access_approved: true)
    @actor.role_assignments.create!(scope_type: "event", event: @event, role: "admin")
    get @path, params: { print: "1" }
    assert_select "tbody tr", text: /Alex Adams/
    assert_not_includes response.body, "North"
    @event.event_permission_grants.create!(recipient: "person:#{@actor.id}", capability: "privileged_rooms", coverage: "event")
    get @path
    assert_select "tbody tr", text: /Alex Adams.*North.*101/m
  end

  test "print refreshes assigned staff and students with their own beds before a snapshot" do
    @event.staff_assignments.create!(person: @lead, event_organization: @alpha, title: "Instructor")
    get event_path(@event)
    assert_select "a[href=?]", event_reports_path(@event), text: "Reports"
    get event_reports_path(@event)
    assert_select "a[href=?]", @path, text: /Flight rosters/
    get @path
    assert_response :success
    assert_includes response.headers["Cache-Control"], "no-store"
    assert_select ".flight-sheet", count: 2
    assert_select ".flight-sheet tfoot .disclosure", count: 2
    assert_select "tbody tr", text: /TBD/
    @room.update!(name: "102")
    get @path, params: { organization_id: @squadron.id, print: "1" }
    assert_select "[data-controller=print-report]"
    assert_select "nav[aria-label=Breadcrumb] a[href=?]", event_reports_path(@event), text: "Reports"
    assert_select ".flight-heading h2", "First Squadron › Alpha"
    assert_select "tbody tr", count: 2
    assert_select "tbody tr:first-child", text: /C\/Capt Lee Jones.*Commander \/ Instructor.*North.*102.*2/m
    assert_select "tbody tr:last-child", text: /C\/Amn Alex Adams.*001.*North.*102.*1/m
    assert_not_includes response.body, "Smith"
    get @path, params: { dorms: "0" }
    assert_not_includes response.body, "North"
  end

  test "staff access follows the assigned branch and does not grant housing access" do
    @event.update!(activity_director: @lead)
    get event_reports_path(@event)
    assert_response :forbidden
    get @path
    assert_response :forbidden
    @event.staff_assignments.create!(person: @actor, event_organization: @squadron, access_approved: true)
    get @path
    assert_response :forbidden
    grant = @event.event_permission_grants.create!(recipient: "person:#{@actor.id}", capability: "flight_rosters", coverage: "unit")
    get @path
    assert_response :success
    assert_select ".flight-sheet", count: 0
    grant.update!(coverage: "tree")
    get @path
    assert_response :success
    assert_select "tbody tr", text: /Adams/
    assert_not_includes response.body, "Smith"
    assert_not_includes response.body, "North"
    assert_select "td", text: "Restricted"
    get @path, params: { organization_id: @bravo.id, print: "1" }
    assert_response :not_found
    @event.event_permission_grants.create!(recipient: "person:#{@actor.id}", capability: "housing", coverage: "event")
    get @path, params: { organization_id: @alpha.id }
    assert_select "td", text: "North"
    assert_not_includes response.body, "Smith"
  end

  test "only confirmed cadet no-shows are struck out on the roster and printout" do
    senior = Person.create!(local_name: "Senior", local_rank: "Maj")
    @event.staff_assignments.create!(person: senior, event_organization: @alpha)
    Accountability::Roster.new(@event).freeze!
    @event.attendees.where(person: [ @student.person, @lead, senior ]).each { |a| a.update!(status: "absent") }

    [ {}, { print: "1", duplex: "1" } ].each do |filters|
      get @path, params: filters
      assert_select "tbody s", count: 2
      assert_select "tbody s", text: "C/Capt Lee Jones"
      assert_select "tbody s", text: "C/Amn Alex Adams"
      assert_select "tbody span", text: "No show", count: 2
      assert_select "tbody tr", text: /Adams.*North.*101/m
    end

    @event.attendees.find_by!(person: @student.person).update!(status: "present")
    get @path, params: { signed_in: "1" }
    assert_select "tbody tr", count: 1, text: /Adams/
    assert_select "tbody s", count: 0
  end

  test "signed in filters out unarrived people and keeps temporary departures" do
    Accountability::Roster.new(@event).freeze!
    @event.attendees.find_by!(person: @student.person).update!(status: "away")
    get @path, params: { signed_in: "1" }
    assert_select "tbody tr", count: 1, text: /Adams/
    assert_select ".flight-sheet", count: 1
  end

  private
    def register(capid, name, unit)
      @event.students.create!(person: Person.create!(capid: capid), registration_id: capid,
        registration_status: "Slotted", slotted: true, event_organization: unit, grade: "C/Amn",
        first_name: "Alex", last_name: name, registration_data: "{}", registration_digest: "sample")
    end
end
