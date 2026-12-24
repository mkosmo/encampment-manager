require "test_helper"

class HousingTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @director = Person.create!(local_name: "Director", local_rank: "Maj")
    @user = users(:one)
    @user.update!(person: @director)
    sign_in @user
    unit = CAPWATCH::Organization.create!(orgid: "115", name: "Example Wing")
    @event = Event.create!(name: "Test Camp", activity_director: @director, organization: unit)
    @staff = Person.create!(local_name: "Staff Member", local_rank: "Capt")
    @event.staff_assignments.create!(person: @staff)
    @student = Person.create!(capid: "100001")
    @registration = @event.students.create!(person: @student, registration_id: "1", slotted: true,
      registration_status: "Slotted", first_name: "Alex", last_name: "Student", grade: "C/Amn",
      registration_data: "{}", registration_digest: "sample")
    post building_event_housing_path(@event), params: { name: "North" }
    @building = @event.dorm_buildings.sole
    @room = add_room("101")
    @first, @second = @room.dorm_beds.to_a
  end

  test "bed exemptions affect only housing demand and are reversible" do
    path = exempt_event_housing_path(@event)
    post path, params: { exempt_person_id: @student.id }
    assert_redirected_to event_housing_path(@event)
    assert_equal @user.id, @event.bed_exemptions.sole.versions.last.whodunnit
    get event_housing_path(@event)
    assert_select "header p", text: /2 unassigned/
    assert_select "select#person_id option[value=?]", @student.id, count: 0
    assert_select "summary", text: "No bed needed (1)"
    board = CommandDashboard.new(@event)
    assert_equal 2, board.unhoused
    assert_equal 3, board.eligible
    assert_includes DormBed.eligible_ids(@event), @student.id
    assign(@first, @student)
    assert_nil @first.reload.person_id

    delete restore_event_housing_path(@event), params: { person_id: @student.id }
    assert_equal 3, CommandDashboard.new(@event).unhoused
    assign(@first, @student)
    assert_equal @student.id, @first.reload.person_id
    assert_no_difference "BedExemption.count" do
      post path, params: { exempt_person_id: @student.id }
      post path, params: { exempt_person_id: Person.create!(local_name: "Other").id }
    end
  end

  test "available and spare beds have separate totals and share the default picker" do
    @first.update!(person: @student)
    DormRoom::STATUSES.each do |status, label|
      @room.update!(status: status)
      open_count = status == "available" ? 1 : 0
      spare_count = status == "spare" ? 1 : 0
      get event_housing_path(@event)
      assert_select "header p", text: /1 occupied · #{open_count} open · #{spare_count} spare/
      assert_select "summary span", text: "1 room · 1 occupied · #{open_count} open · #{spare_count} spare"
      assert_select "select#bed_id option[value=?]", @second.id, count: open_count + spare_count
      next if open_count + spare_count > 0

      assert_select "span", text: label
      get event_housing_path(@event, include_unavailable: 1)
      assert_select "select#bed_id option[value=?]", @second.id, text: /#{label}/
      assert_select "header p", text: /1 occupied · 0 open/
    end
  end

  test "unavailable vacancies stay out of open totals even when included for assignment" do
    @first.update!(person: @student)
    @room.update!(status: "unavailable")
    @event.dorm_buildings.create!(name: "South").dorm_rooms.new.configure!({ name: "201" }, 2)

    get event_housing_path(@event)
    assert_select "header p", text: /1 occupied · 2 open · 0 spare · 2 unassigned/
    assert_select "summary span", text: "1 room · 1 occupied · 0 open · 0 spare"
    assert_select "summary span", text: "1 room · 0 occupied · 2 open · 0 spare"
    assert_select "span", text: "Unavailable"
    assert_select "select#bed_id option[value=?]", @second.id, count: 0

    get event_housing_path(@event, include_unavailable: 1)
    assert_select "header p", text: /1 occupied · 2 open · 0 spare · 2 unassigned/
    assert_select "select#bed_id option[value=?]", @second.id, text: /Unavailable/
  end

  test "housing access alone cannot reveal or modify a privileged room or its beds" do
    public_room = add_room("102")
    @room.update!(privileged: true)
    @first.update!(person: @student)
    @event.update!(activity_director: @staff)
    @event.staff_assignments.create!(person: @director, access_approved: true)
    recipient = "person:#{@director.id}"
    %w[housing details print].each do |key|
      @event.event_permission_grants.create!(capability: key, recipient: recipient, coverage: "event")
    end
    Accountability::Roster.new(@event).freeze!
    attendee = @event.attendees.find_by!(person: @student)
    get event_housing_path(@event)
    assert_response :success
    assert_select "h3", count: 1, text: /Room 102/
    assert_select "input[name='room[privileged]']", count: 0
    assert_select "p", text: /0 occupied · 2 open/
    [ @room, @first, @second, @student ].each { |record| assert_not_includes response.body, record.id }
    get event_attendee_path(@event, attendee)
    assert_response :success
    assert_not_includes response.body, "Room: 101"
    get label_event_attendee_path(@event, attendee, kind: "luggage")
    assert_response :success
    assert_not_includes response.body, "Room: 101"

    patch release_event_housing_path(@event), params: { bed_id: @first.id, person_id: @student.id }
    assert_response :not_found
    sign_in @user
    patch assign_event_housing_path(@event), params: { bed_id: @second.id, person_id: @director.id }
    assert_response :not_found
    sign_in @user
    patch edit_room_event_housing_path(@event), params: { room_id: @room.id, room: { privileged: "0" }, beds: 3 }
    assert_response :not_found
    sign_in @user
    delete remove_room_event_housing_path(@event), params: { room_id: @room.id }
    assert_response :not_found
    sign_in @user
    patch edit_room_event_housing_path(@event), params: { room_id: public_room.id, room: { privileged: "1" }, beds: 2 }
    assert_response :forbidden
    patch rename_event_housing_path(@event), params: { building_id: @building.id, name: "Changed" }
    assert_response :forbidden
    assert @room.reload.privileged?
    assert_nil @second.reload.person_id
    assert_equal @student.id, @first.reload.person_id

    @event.event_permission_grants.create!(capability: "privileged_rooms", recipient: recipient, coverage: "event")
    get event_housing_path(@event)
    assert_select "h3", text: /Room 101/
    get event_attendee_path(@event, attendee)
    assert_includes response.body, "Room: 101"
    patch release_event_housing_path(@event), params: { bed_id: @first.id, person_id: @student.id }
    assert_nil @first.reload.person_id
  end

  test "housing managers can mark a room privileged and restore it" do
    assert_not @room.privileged?
    patch edit_room_event_housing_path(@event), params: { room_id: @room.id, room: { privileged: "1" }, beds: 2 }
    assert @room.reload.privileged?
    follow_redirect!
    assert_select "input[name='room[privileged]'][checked]", count: 1
    patch edit_room_event_housing_path(@event), params: { room_id: @room.id, room: { privileged: "0" }, beds: 2 }
    assert_not @room.reload.privileged?
  end

  test "assign before snapshot and refresh card, revision and both labels from the room only" do
    other = add_room("102")
    get event_housing_path(@event)
    assert_response :success
    assert_select "option[value=?]", @student.id, text: /Alex Student/
    assert_select "h3", text: /Suite A/, count: 2
    assert_select "p", "Connected rooms: 102"
    assign(@first, @student)
    assign(other.dorm_beds.first, @director)
    assert_equal @user.id.to_s, @first.reload.versions.last.whodunnit
    Accountability::Roster.new(@event).freeze!
    attendee = @event.attendees.find_by!(person: @student)
    %w[checklist luggage].each do |kind|
      get label_event_attendee_path(@event, attendee, kind: kind)
      assert_response :success
      assert_select ".roommate", count: 0
    end
    roster = Accountability::Roster.new(@event)
    revision = roster.profile(attendee).revision
    assign(@second, @staff)
    assert_not_equal revision, roster.profile(attendee).revision
    get event_attendee_path(@event, attendee)
    assert_select "p", "Dorm: North · Room: 101 · Bed 1"
    assert_select "p", "Roommate: Capt Staff Member"
    %w[checklist luggage].each do |kind|
      get label_event_attendee_path(@event, attendee, kind: kind)
      assert_includes response.body, "Dorm: North"
      assert_includes response.body, "Room: 101"
      assert_select ".roommate", "Roommate: Capt Staff Member"
    end
    get label_event_attendee_path(@event, @event.attendees.find_by!(person: @staff), kind: "checklist")
    assert_select ".roommate", "Roommate: C/Amn Alex Student"
    patch release_event_housing_path(@event), params: { bed_id: @second.id, person_id: @staff.id }
    get event_attendee_path(@event, attendee)
    assert_response :success
    assert_not_includes response.body, "Roommate:"
    @room.configure!({}, 1)
    get event_attendee_path(@event, attendee)
    assert_select "p", "Dorm: North · Room: 101 · Bed 1"
    assert_not_includes response.body, "Roommate:"
    %w[checklist luggage].each do |kind|
      get label_event_attendee_path(@event, attendee, kind: kind)
      assert_response :success
      assert_select ".roommate", count: 0
    end
  end

  test "labels do not restrict occupancy and occupied beds cannot be overwritten or removed" do
    DormRoom::STATUSES.each_key do |status|
      patch edit_room_event_housing_path(@event), params: { room_id: @room.id, room: { status: status }, beds: 2 }
      assert_equal status, @room.reload.status
      assign(@second, @staff)
      assert_equal @staff.id, @second.reload.person_id
      patch release_event_housing_path(@event), params: { bed_id: @second.id, person_id: @staff.id }
    end
    assign(@second, @staff)
    assign(@second, @director)
    assign(@first, @staff)
    patch release_event_housing_path(@event), params: { bed_id: @second.id, person_id: @director.id }
    assert_nil @first.reload.person_id
    assert_equal @staff.id, @second.reload.person_id
    patch edit_room_event_housing_path(@event), params: { room_id: @room.id, room: { name: "Changed" }, beds: 1 }
    assert_equal "101", @room.reload.name
    delete remove_room_event_housing_path(@event), params: { room_id: @room.id }
    assert_equal 2, @room.reload.dorm_beds.size
  end

  test "reject unrelated people, alternate students, and another event's beds" do
    @registration.update!(slotted: false)
    assign(@first, @student)
    assert_nil @first.reload.person_id
    stranger = Person.create!(local_name: "Other Director")
    assign(@first, stranger)
    assert_nil @first.reload.person_id
    other = Event.create!(name: "Other", activity_director: stranger, organization: @event.organization)
    room = other.dorm_buildings.create!(name: "North").dorm_rooms.new
    room.configure!({ name: "101" }, 1)
    patch assign_event_housing_path(@event), params: { bed_id: room.dorm_beds.sole.id, person_id: @staff.id }
    assert_response :not_found
  end

  test "room resizing keeps occupants and flags a registration lost during refresh" do
    assign(@first, @student)
    patch edit_room_event_housing_path(@event), params: { room_id: @room.id, room: { suite: "" }, beds: 3 }
    assert_equal [ 1, 2, 3 ], @room.reload.dorm_beds.pluck(:number)
    assert_nil @room.suite
    @registration.destroy!
    get event_housing_path(@event)
    assert_select "strong", /No longer on eligible roster/
    assert_equal @student.id, @first.reload.person_id
    patch release_event_housing_path(@event), params: { bed_id: @first.id, person_id: @student.id }
    delete remove_room_event_housing_path(@event), params: { room_id: @room.id }
    assert_empty @event.dorm_beds
    delete remove_building_event_housing_path(@event), params: { building_id: @building.id }
    assert_empty @event.dorm_buildings
  end

  test "housing requires event wide permission" do
    @event.update!(activity_director: @staff)
    @event.staff_assignments.create!(person: @director, access_approved: true)
    get event_path(@event)
    assert_response :success
    assert_select "a[href=?]", event_housing_path(@event), count: 0
    get event_housing_path(@event)
    assert_response :forbidden
    patch assign_event_housing_path(@event), params: { bed_id: @first.id, person_id: @staff.id }
    assert_response :forbidden
    grant = @event.event_permission_grants.new(recipient: "person:#{@director.id}", capability: "housing", coverage: "unit")
    assert_not grant.valid?
    grant.update!(coverage: "event")
    get event_housing_path(@event)
    assert_response :success
    assign(@first, @staff)
    assert_equal @staff.id, @first.reload.person_id
  end

  private
    def add_room(name)
      post room_event_housing_path(@event), params: { building_id: @building.id, room: { name: name, suite: "A" }, beds: 2 }
      @building.dorm_rooms.find_by!(name: name)
    end

    def assign(bed, person)
      patch assign_event_housing_path(@event), params: { bed_id: bed.id, person_id: person.id }
      assert_redirected_to event_housing_path(@event)
    end
end
