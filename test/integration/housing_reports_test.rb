require "test_helper"

class HousingReportsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @director = Person.create!(local_name: "Director")
    user = users(:one)
    user.update!(person: @director)
    sign_in user
    wing = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    @event = Event.create!(name: "Camp", organization: wing, activity_director: @director)
    @building = @event.dorm_buildings.create!(name: "North")
    @room = @building.dorm_rooms.build
    @room.configure!({ name: "102", suite: "A", status: "spare" }, 2)
    @building.dorm_rooms.build.configure!({ name: "99", status: "maintenance" }, 1)
    flight = @event.event_organizations.create!(name: "Alpha Flight", student_assignable: true)
    student = Person.create!(capid: "012345")
    @event.students.create!(person: student, registration_id: "1", registration_status: "Slotted",
      slotted: true, first_name: "Alex", last_name: "Example", grade: "C/Amn", event_organization: flight,
      registration_data: "{}", registration_digest: "sample")
    @staff = Person.create!(local_name: "Sam Jones", local_rank: "Capt")
    @event.staff_assignments.create!(person: @staff, event_organization: flight)
    @room.dorm_beds.first.update!(person: student)
    @room.dorm_beds.last.update!(person: @staff)
    @cards = event_reports_door_cards_path(@event)
    @rosters = event_reports_dormitory_rosters_path(@event)
  end

  test "privileged rooms are omitted before counts, selections and printing unless explicitly authorized or director" do
    vacant = @building.dorm_rooms.find_by!(name: "99")
    vacant.update!(privileged: true)
    get @rosters
    assert_select "tbody tr", count: 3
    get @cards
    assert_select ".door-card", count: 2

    @event.update!(activity_director: @staff)
    @event.staff_assignments.create!(person: @director, access_approved: true)
    @director.role_assignments.create!(scope_type: "event", event: @event, role: "admin")
    users(:one).update!(otp_secret: User.generate_otp_secret, otp_required_for_login: true)
    sign_in users(:one)
    get @rosters, params: { print: "1", show_privileged: "1" }
    assert_select "#show_privileged", count: 0
    assert_select "tbody tr", count: 2
    assert_select "thead", text: /1 room .* 0 vacant/
    assert_not_includes response.body, vacant.id
    get @cards, params: { print: "1", show_privileged: "1" }
    assert_select "#show_privileged", count: 0
    assert_select ".door-card", count: 1
    assert_not_includes response.body, vacant.id
    get @rosters, params: { selection: vacant.id }
    assert_response :not_found
    sign_in users(:one)
    @room.update!(privileged: true)
    get @rosters, params: { roommates: "1" }
    assert_not_includes response.body, @building.id
    assert_not_includes response.body, "Sam Jones"
    assert_select "tbody", count: 0
    get @cards, params: { selection: @room.id }
    assert_response :not_found
    sign_in users(:one)

    grant = @event.event_permission_grants.build(capability: "privileged_rooms", coverage: "event", recipient: "staff")
    assert_not grant.valid?
    grant.update!(recipient: "person:#{@director.id}")
    get @rosters, params: { show_privileged: "0" }
    assert_select "#show_privileged:not([checked])"
    assert_select "tbody", count: 0
    get @rosters
    assert_select "tbody tr", count: 3
    get @cards
    assert_select ".door-card", count: 2
  end

  test "director can exclude privileged rooms from roster and card previews and printing" do
    @room.update!(privileged: true)
    [ @rosters, @cards ].each do |path|
      get path
      assert_select "#show_privileged[checked]"
      assert_includes response.body, "Sam Jones"

      [ "0", "1" ].each do |print|
        get path, params: { show_privileged: "0", print: print }
        assert_select "#show_privileged:not([checked])"
        assert_not_includes response.body, "Sam Jones"
        assert_select "thead", text: /1 room .* 0 occupied .* 1 vacant/ if path == @rosters
        assert_select ".door-card", count: 1 if path == @cards
      end
    end
  end

  test "dormitory rosters omit unavailable rooms and their beds unless requested" do
    vacant = @building.dorm_rooms.find_by!(name: "99")
    vacant.update!(status: "unavailable")
    get @rosters
    assert_select "#show_unavailable:not([checked])"
    assert_select "tbody tr", count: 2
    assert_select "thead", text: /1 room .* 2 occupied .* 0 vacant .* 2 beds/
    get @rosters, params: { show_unavailable: "1", print: "1" }
    assert_select "#show_unavailable[checked]"
    assert_select "tbody tr", text: /99.*Unavailable/m
    assert_select "thead", text: /2 rooms .* 2 occupied .* 1 vacant .* 3 beds/
    get @rosters, params: { show_unavailable: "1", occupied: "1" }
    assert_select "tbody tr", count: 2
    get @rosters, params: { selection: vacant.id, show_unavailable: "0" }
    assert_response :success
    assert_select "tbody", count: 0
    get @cards
    assert_select ".door-card", count: 2
  end

  test "optional gender column uses CAPWATCH then student registration and leaves unknown beds blank" do
    @event.students.sole.update!(registration_data: { Gender: "Female" }.to_json)
    get @rosters
    assert_select "#column_gender:not([checked])"
    assert_select "th.dorm-gender", count: 0

    get @rosters, params: { columns: %w[gender name], print: "1" }
    assert_select "th.dorm-gender:first-child", text: "M/F"
    assert_select "tbody td.dorm-gender:first-child", count: 3
    assert_equal [ "", "F", "" ], css_select("tbody tr td:first-child").map(&:text)

    CAPWATCH::Member.create!(capid: "012345", gender: "MALE")
    @staff.update!(capid: "654321")
    CAPWATCH::Member.create!(capid: "654321", gender: "FEMALE")
    get @rosters
    assert_equal [ "", "M", "F" ], css_select("tbody tr td:first-child").map(&:text)
  end

  test "ordered columns persist across roster requests and classify occupants" do
    @building.dorm_rooms.find_by!(name: "99").dorm_beds.first.update!(person: @director)
    @director.update!(local_rank: "Maj")
    @staff.update!(local_rank: "C/Capt")
    get @rosters, params: { columns: %w[type name room type bogus], print: "1" }
    assert_equal [ "Attendee type", "Grade & name", "Room" ], css_select("th[scope=col]").map(&:text)
    assert_select "tbody tr", text: /Student.*Alex Example/m
    assert_select "tbody tr", text: /Cadre.*Sam Jones/m
    assert_select "tbody tr", text: /Senior.*Director/m
    assert_select "tfoot td[colspan='3']"
    get @rosters
    assert_select "th.dorm-heading[colspan='3']"
    assert_select "#column_suite:not([checked])"
    assert_select "tbody td", text: "012345", count: 0
    get @rosters, params: { columns: [ "bogus" ] }
    assert_select "th[scope=col]", count: 7
  end

  test "building roster includes vacancies, status and suite in natural room order" do
    get @rosters, params: { selection: @building.id }
    assert_response :success
    assert_includes response.headers["Cache-Control"], "no-store"
    assert_select "tbody tr", count: 3
    assert_select "tbody:first-of-type", text: /99.*Maintenance.*Vacant/m
    assert_select "tbody tr", text: /102.*A.*Spare.*C\/Amn Alex Example.*012345.*Alpha Flight/m
    assert_select "tfoot .disclosure"
    get @rosters, params: { occupied: "1" }
    assert_select "tbody tr", count: 2
  end

  test "organization, audience and roommate filters apply to previews and printouts" do
    squadron = @event.event_organizations.create!(name: "Squadron")
    flight = @event.event_organizations.find_by!(name: "Alpha Flight")
    flight.update!(parent: squadron)
    other = @event.event_organizations.create!(name: "Other")
    @event.staff_assignments.find_by!(person: @staff).update!(event_organization: other)
    @building.dorm_rooms.find_by!(name: "99").dorm_beds.first.update!(person: @director)

    get @rosters, params: { organization_id: squadron.id }
    assert_response :success
    assert_select "select#organization_id option[selected]", text: "Squadron"
    assert_select "input#roommates[checked]"
    assert_select "tbody tr", count: 2
    assert_select "tbody", text: /Sam Jones/
    assert_select "thead", text: /Squadron and subordinates/

    get @rosters, params: { selection: @building.id, organization_id: flight.id, roommates: "0", print: "1" }
    assert_select "input#roommates[checked]", count: 0
    assert_select "tbody tr", count: 1
    assert_select "tbody", text: /Alex Example/
    assert_not_includes response.body, "Sam Jones"

    get @rosters, params: { audience: "students", organization_id: squadron.id }
    assert_select "tbody tr", count: 1
    assert_select "tbody", text: /Alex Example/
    get @rosters, params: { audience: "staff", organization_id: squadron.id }
    assert_select "tbody", count: 0
    get @rosters, params: { audience: "staff" }
    assert_select "tbody tr", count: 2
    assert_not_includes response.body, "Alex Example"
    get @rosters, params: { organization_id: SecureRandom.uuid }
    assert_response :not_found
  end

  test "cards are refreshed, filtered and omit CAPIDs in every format" do
    Reports::Housing::FORMATS.each_key do |format|
      get @cards, params: { selection: @room.id, size: format }
      assert_response :success
      assert_select ".door-#{format} .door-card", count: 1
      assert_select ".door-card li", text: /Bed 1.*C\/Amn Alex Example.*Alpha Flight/m
      assert_select ".door-card li", text: /Bed 2.*Capt Sam Jones.*Alpha Flight/m
      assert_select ".door-card .disclosure"
      assert_not_includes response.body, "012345"
    end
    @room.dorm_beds.last.update!(person: nil)
    get @cards, params: { size: "half", print: "1" }
    assert_select ".door-sheet", count: 1
    assert_select ".door-card", count: 2
    assert_not_includes response.body, "Sam Jones"
  end

  test "numbered continuation cards include each bed once" do
    @room.configure!({}, 9)
    get @cards, params: { size: "half", selection: @room.id }
    assert_select ".door-sheet", count: 2
    assert_select ".door-card", count: 3
    assert_select ".door-card small", text: "Card 3 of 3"
    assert_equal (1..9).map { |n| "Bed #{n}" }, css_select(".door-card li span").map(&:text)
  end

  test "report grants are independent from each other and housing management" do
    @event.update!(activity_director: @staff)
    @event.staff_assignments.create!(person: @director, access_approved: true)
    recipient = "person:#{@director.id}"
    housing = @event.event_permission_grants.create!(recipient: recipient, capability: "housing", coverage: "event")
    get @cards
    assert_response :forbidden
    get @rosters
    assert_response :forbidden
    housing.destroy!
    grant = @event.event_permission_grants.create!(recipient: recipient, capability: "door_cards", coverage: "event")
    get event_reports_path(@event)
    assert_select "a[href=?]", @cards
    assert_select "a[href=?]", @rosters, count: 0
    get @cards
    assert_response :success
    assert_select "a[href=?]", event_housing_path(@event), count: 0
    get @rosters
    assert_response :forbidden
    get event_housing_path(@event)
    assert_response :forbidden
    grant.update!(capability: "dormitory_rosters")
    get @cards
    assert_response :forbidden
    get @rosters
    assert_response :success
    assert_select "tbody tr", count: 3
  end

  test "scoped housing reports show all roommates but no other rooms in the same suite" do
    @event.update!(activity_director: @staff)
    squadron = @event.event_organizations.create!(name: "Squadron")
    @event.event_organizations.find_by!(name: "Alpha Flight").update!(parent: squadron)
    @event.staff_assignments.find_by!(person: @staff).update!(event_organization: nil)
    @event.staff_assignments.create!(person: @director, event_organization: squadron, access_approved: true)
    outside = @building.dorm_rooms.find_by!(name: "99")
    outside.update!(suite: "A")
    outsider = Person.create!(local_name: "Other Occupant")
    @event.staff_assignments.create!(person: outsider)
    outside.dorm_beds.first.update!(person: outsider)
    grant = @event.event_permission_grants.create!(recipient: "person:#{@director.id}", capability: "door_cards", coverage: "unit")
    get @cards
    assert_select ".door-card", count: 0
    grant.update!(coverage: "tree")
    @event.event_permission_grants.create!(recipient: grant.recipient, capability: "dormitory_rosters", coverage: "tree")
    get @rosters, params: { organization_id: squadron.id, roommates: "0" }
    assert_select "tbody tr", count: 1
    assert_not_includes response.body, "Sam Jones"
    forbidden = @event.event_organizations.create!(name: "Excluded")
    get @rosters, params: { organization_id: forbidden.id }
    assert_response :not_found
    sign_in users(:one)
    [ @cards, @rosters ].each do |path|
      get path, params: { selection: @building.id, print: "1" }
      assert_response :success
      assert_includes response.body, "Alex Example"
      assert_includes response.body, "Sam Jones"
      assert_not_includes response.body, "Other Occupant"
      assert_not_includes response.body, outside.id
      get path, params: { selection: outside.id }
      assert_response :not_found
      sign_in users(:one)
    end
  end

  test "cannot select another event's rooms" do
    other = Event.create!(name: "Another", organization: @event.organization, activity_director: @director)
    foreign = other.dorm_buildings.create!(name: "South")
    foreign.dorm_rooms.build.configure!({ name: "101" }, 1)
    get @cards, params: { selection: foreign.dorm_rooms.sole.id }
    assert_response :not_found
    sign_in users(:one)
    get @rosters, params: { selection: foreign.id }
    assert_response :not_found
  end
end
