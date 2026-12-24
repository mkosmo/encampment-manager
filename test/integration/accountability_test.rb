require "test_helper"

class AccountabilityTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @operator = Person.create!(local_name: "Director")
    @user = users(:one)
    @user.update!(person: @operator, otp_secret: User.generate_otp_secret, otp_required_for_login: true)
    sign_in @user
    unit = CAPWATCH::Organization.create!(orgid: "115", name: "Example Wing")
    @event = Event.create!(name: "Test Camp", activity_director: @operator, organization: unit)
    @lead = Person.create!(local_name: "Team Lead", local_rank: "C/Capt", capid: "01234")
    @event.staff_assignments.create!(person: @lead, title: "Commander")
    @event.staff_assignments.create!(person: @lead, title: "Instructor")
    @student = register("002", true)
    @alternate = register("003", false)
    post snapshot_event_accountability_path(@event)
    assert_redirected_to event_accountability_path(@event)
    @person = @event.attendees.find_by!(person: @student.person)
  end

  test "final sign-out acknowledges the current loans and links to just this holder" do
    sign_in_student
    room = @event.dorm_buildings.create!(name: "691").dorm_rooms.create!(name: "101")
    key = room.room_keys.create!(event: @event, number: 1)
    loan = key.loans.create!(event: @event, person: @person.person, user: @user)
    other = room.room_keys.create!(event: @event, number: 2)
    other.loans.create!(event: @event, person: @lead, user: @user)
    get event_attendee_path(@event, @person)
    link = event_room_keys_path(@event, tab: "returns", capid: "002")
    assert_select "a[href=?]", link, text: "Check in keys"
    confirmation = css_select("input[name=keys_confirmation][required]").first["value"]
    get link
    assert_select "input[name='selected[]']", count: 1
    assert_includes response.body, key.label
    assert_not_includes response.body, other.label

    move("sign_out", responsible_party: "Guardian")
    assert_equal "present", @person.reload.status
    loan.update!(returned_at: Time.current, returned_by: @user)
    key.loans.create!(event: @event, person: @person.person, user: @user)
    move("sign_out", responsible_party: "Guardian", keys_confirmation: confirmation)
    assert_equal "present", @person.reload.status
    @event.update!(accountability_phase: "out_processing")
    get event_attendee_path(@event, @person)
    move("sign_out", responsible_party: "Guardian", keys_confirmation: css_select("input[name=keys_confirmation]").first["value"])
    assert_equal "departed", @person.reload.status
    assert_includes @person.movements.find_by!(action: "sign_out").arrival_note, "outstanding room keys"
    assert_equal 2, @event.room_key_loans.where(returned_at: nil).count
  end

  test "closing accountability requires confirmation even for keys held outside the roster" do
    @event.update!(accountability_phase: "active")
    room = @event.dorm_buildings.create!(name: "691").dorm_rooms.create!(name: "101")
    key = room.room_keys.create!(event: @event, number: 1)
    key.loans.create!(event: @event, person: Person.create!(local_name: "Visitor"), user: @user)
    path = transition_event_accountability_path(@event)
    post path, params: { from: "active", to: "out_processing" }
    assert_equal "out_processing", @event.reload.accountability_phase
    close = { from: "out_processing", to: "closed" }
    post path, params: close
    assert_equal "out_processing", @event.reload.accountability_phase
    get event_accountability_path(@event)
    confirmation = css_select("input[name=keys_confirmation][required]").first["value"]
    post path, params: close.merge(keys_confirmation: confirmation)
    assert_equal "closed", @event.reload.accountability_phase
  end

  test "location scans narrow both the live report and writes by attendee type" do
    @event.update!(accountability_phase: "active")
    @person.update!(status: "present")
    @event.attendees.find_by!(person: @lead).update!(status: "present")
    path = event_location_scan_path(@event)
    filters = { location: "Pickup", groups: %w[cadre] }
    get path, params: filters.merge(live: 1)
    assert_includes response.body, "01234"
    assert_not_includes response.body, "002"
    post path, params: filters.merge(scan_code: "002"), as: :json
    assert_response :unprocessable_entity
    assert_empty @person.movements
    get path, params: filters.merge(groups: %w[student], live: 1)
    assert_includes response.body, "002"
    assert_not_includes response.body, "01234"
    get path, params: filters.merge(groups: %w[student cadre])
    assert_includes response.body, "All on site (2)"
    get path, params: filters.merge(groups: %w[senior])
    assert_includes response.body, "All on site (0)"
  end

  test "pickup report distinguishes earlier scans and manual moves from this pickup" do
    @event.update!(accountability_phase: "active")
    path = event_location_scan_path(@event)
    scan = { location: "Career fair", scan_code: "002" }
    post path, params: scan, as: :json
    assert_response :unprocessable_entity
    @person.update!(status: "present")
    @event.attendees.find_by!(person: @lead).update!(status: "away")
    travel_to 2.hours.ago do
      post path, params: scan, as: :json
      assert_response :success
    end
    filters = { location: "Career Fair", since: 1.hour.ago.in_time_zone(@event.meal_time_zone).strftime("%Y-%m-%dT%H:%M"), view: "missing" }
    operations = Accountability::Operations.new(@event, @user)
    operations.move!(@person.reload, movement: "relocate", location: "Career Fair")
    get path, params: filters
    assert_response :success
    assert_includes response.body, "Not scanned (1)"
    assert_includes response.body, "All on site (1)"
    2.times do
      post path, params: scan, as: :json
      assert_response :success
    end
    operations.move!(@person.reload, movement: "relocate", location: "Bus 2")
    get path, params: filters
    assert_includes response.body, "Not scanned (0)"
    assert_includes response.body, "No attendees match"
    get path, params: filters.merge(view: "scanned", live: 1)
    assert_includes response.body, "Scanned (1)"
    assert_includes response.body, "Bus 2"
  end

  test "attendee breadcrumb includes the event and accountability dashboard" do
    get event_attendee_path(@event, @person)
    assert_select "nav[aria-label=Breadcrumb] ol" do
      assert_select "li:nth-child(1) a[href=?]", events_path
      assert_select "li:nth-child(2) a[href=?]", event_path(@event)
      assert_select "li:nth-child(3) a[href=?]", event_accountability_path(@event)
      assert_select "li[aria-current=page]", text: "Attendee"
    end
  end

  test "attendee links use live CAPIDs or guest UUIDs and still accept UUID bookmarks" do
    staff = @event.attendees.find_by!(person: @lead)
    guest = @event.attendees.find_by!(person: @operator)
    assert_equal "/events/test-camp/attendees/01234", event_attendee_path(@event, staff)
    assert_equal guest.id, guest.to_param
    [ staff, staff.id, guest ].each do |identifier|
      get event_attendee_path(@event, identifier)
      assert_response :success
    end

    @lead.update!(capid: "09876")
    assert_equal "09876", staff.reload.to_param
    get event_attendee_path(@event, "01234")
    assert_response :not_found
    get event_attendee_path(@event, staff)
    assert_response :success
  end

  test "an attendee CAPID from another event cannot be used here" do
    other = Event.create!(name: "Other Camp", activity_director: @operator, organization: @event.organization)
    get event_attendee_path(other, @person)
    assert_response :not_found
    patch late_event_attendee_path(other, @person), params: { expected_late: "1", revision: @person.lock_version }
    assert_response :not_found
    refute @person.reload.expected_late?
  end

  test "apparel exceptions keep sizes and print immediately for students and staff" do
    @student.update!(shirt_size_override: "XL")
    @event.lock_shirt_sizes!
    patch event_shirt_sizes_path(@event), params: { student_id: @student.id, edit_items: "1" }
    assert_redirected_to edit_event_apparel_exclusion_path(@event, @student.person_id)
    follow_redirect!
    assert_select "option", text: "NONE"
    key = ApparelPlan.new(@event).items.first.fetch("key")
    path = event_apparel_exclusion_path(@event, @student.person_id)
    patch path, params: { items: { key => "none" } }
    assert_response :see_other
    assert_equal @user.id, @event.apparel_exclusions.sole.versions.last.whodunnit
    get label_event_attendee_path(@event, @person, kind: "checklist")
    assert_select ".shirt b", "NONE (XL)"
    get event_attendee_path(@event, @person)
    assert_select "strong", "NONE (XL)"
    patch event_shirt_sizes_path(@event), params: { student_id: @student.id, shirt_size_override: "S" }
    get label_event_attendee_path(@event, @person, kind: "checklist")
    assert_select ".shirt b", "NONE (S)"
    patch path, params: { items: { key => "standard" } }
    assert_empty @event.apparel_exclusions.reload
    assert_equal "S", @student.reload.effective_shirt_size

    patch event_staff_shirt_size_path(@event, @lead), params: { size: "2XL" }
    patch event_apparel_exclusion_path(@event, @lead.id), params: { items: { key => "none" } }
    get label_event_attendee_path(@event, @event.attendees.find_by!(person: @lead), kind: "checklist")
    assert_select ".shirt b", "NONE (2XL)"
  end

  test "staff sizes follow the person across positions and refresh on the checklist" do
    get event_staff_shirt_sizes_path(@event)
    assert_response :success
    assert_select "select[name=size]", count: 2
    path = event_staff_shirt_size_path(@event, @lead)
    attendee = @event.attendees.find_by!(person: @lead)
    patch path, params: { size: "2XL" }, headers: { "Turbo-Frame" => "shirt_person_#{@lead.id}" }
    assert_response :success
    assert_select "turbo-frame option[selected]", text: "2XL"
    assert_equal 1, @event.staff_shirt_sizes.sole.versions.count
    get label_event_attendee_path(@event, attendee, kind: "checklist")
    assert_select ".shirt b", "2XL"
    patch path, params: { size: "M" }
    assert_redirected_to event_staff_shirt_sizes_path(@event)
    get event_attendee_path(@event, attendee)
    assert_select "p", "T-shirt M"
    patch path, params: { size: "" }
    get label_event_attendee_path(@event, attendee, kind: "checklist")
    assert_select ".shirt b", "____"
    assert_empty @event.staff_shirt_sizes
  end

  test "staff sizes require staff management, a current staff member and a standard size" do
    patch event_staff_shirt_size_path(@event, @student.person), params: { size: "L" }
    assert_response :not_found
    patch event_staff_shirt_size_path(@event, @lead), params: { size: "XXL" }
    assert_response :unprocessable_content
    patch event_staff_shirt_size_path(@event, @operator), params: { size: "XS" }
    assert_equal "XS", @event.staff_shirt_sizes.sole.size
    @event.update!(activity_director: @lead)
    @event.staff_assignments.create!(person: @operator)
    get event_staff_shirt_sizes_path(@event)
    assert_response :forbidden
    patch event_staff_shirt_size_path(@event, @lead), params: { size: "S" }
    assert_response :forbidden
  end

  test "staff filters distinguish cadre and seniors and include guests only in all staff" do
    @event.arrival_windows.create!(name: "Friday")
    senior = Person.create!(local_name: "Taylor Smith", local_rank: "Maj", capid: "23456")
    @event.staff_assignments.create!(person: senior, title: "Instructor")
    post add_event_accountability_path(@event), params: { person_id: senior.id }
    get event_arrival_windows_path(@event)
    assert_select "option[value=staff]", "All staff"
    assert_select "option[value=senior]", "Senior staff"
    assert_select "[data-groups~=staff]", count: 3
    assert_select "[data-groups~=cadre]", text: /Team Lead/, count: 1
    assert_select "[data-groups~=senior]", text: /Taylor Smith/, count: 1

    get live_event_accountability_path(@event), params: { group: "staff" }
    assert_select "li[data-attendee]", count: 3
    get live_event_accountability_path(@event), params: { group: "cadre" }
    assert_select "li[data-attendee]", count: 1
    assert_select "li[data-attendee] a", "C/Capt Team Lead"
    get live_event_accountability_path(@event), params: { group: "senior" }
    assert_select "li[data-attendee]", count: 1
    assert_select "li[data-attendee] a", "Maj Taylor Smith"
  end

  test "individual no-show supersedes a late flag outside the assigned window" do
    @event.arrival_windows.create!(name: "Staff", opened_at: Time.current)
    @event.update!(accountability_phase: "in_processing")
    @person.update!(expected_late: true, late_note: "Delayed", arrival_window: @event.arrival_windows.create!(name: "Students"))
    get event_attendee_path(@event, @person)
    assert_select "input[name=movement][value=no_show]"
    move("no_show")
    assert_equal "absent", @person.reload.status
    refute @person.expected_late?
    assert_nil @person.late_note
    assert_includes @person.movements.sole.arrival_note, "Delayed"
    assert_no_difference "AttendeeMovement.count" do
      move("no_show")
    end
  end

  test "no-show after drop-off updates an open check and later sign-in prevents another no-show" do
    post start_event_accountability_path(@event)
    move("drop_off")
    Accountability::Operations.new(@event.reload, @user).start_check!("Dinner")
    entry = @person.attendance_entries.sole
    @event.update!(accountability_phase: "active")
    move("no_show")
    assert_equal "absent", @person.reload.status
    assert_equal "absent", entry.reload.status
    get checks_event_accountability_path(@event)
    assert_select "p", text: /1 no-show/
    assert @person.movements.exists?(action: "drop_off")
    @event.update!(accountability_phase: "in_processing")
    move("sign_in", verified: "1")
    assert_equal "pending", entry.reload.status
    assert_equal "present", @person.reload.status
    get event_attendee_path(@event, @person)
    assert_select "input[name=movement][value=no_show]", count: 0
    assert_no_difference "AttendeeMovement.count" do
      move("no_show")
    end
    assert_equal "present", @person.reload.status
  end

  test "dashboard and filters agree on outstanding sign-ins and exclude no-shows and departures" do
    lead = @event.attendees.find_by!(person: @lead)
    director = @event.attendees.find_by!(person: @operator)
    lead.update!(expected_late: true)
    @person.update!(status: "arrived")
    director.update!(status: "absent")
    get live_event_accountability_path(@event), params: { status: "unsigned" }
    labels = [ "All", "Not yet arrived", "At Drop Off", "Signed In", "Not Yet Signed In",
      "Temporarily Out", "Signed Out", "No Show", "Expected Late" ]
    assert_equal labels, css_select("button[data-filter] span").map(&:text)
    assert_equal labels, css_select("select[aria-label='Filter status'] option").map(&:text)
    assert_equal %w[3 1 1 0 2 0 0 1 1], css_select("button[data-filter] strong").map(&:text)
    assert_select "li[data-attendee]", count: 2
    @person.update!(status: "departed")
    get live_event_accountability_path(@event), params: { status: "unsigned" }
    assert_select "[data-filter=unsigned] strong", text: "1"
    assert_select "li[data-attendee]", count: 1
    get live_event_accountability_path(@event), params: { status: "" }
    assert_select "li[data-attendee]", count: 3
  end

  test "manual arrival windows scope expectations and record a wrong-window arrival without blocking it" do
    post event_arrival_windows_path(@event), params: { arrival_window: { name: "Staff" } }
    staff = @event.arrival_windows.sole
    students = @event.arrival_windows.create!(name: "Students")
    lead = @event.attendees.find_by!(person: @lead)
    director = @event.attendees.find_by!(person: @operator)
    patch assign_event_arrival_windows_path(@event), params: {
      window_id: staff.id, selected: [ lead, director ].map { |p| "#{p.id}:#{p.lock_version}" }
    }
    assert_equal 2, staff.attendees.count
    patch assign_event_arrival_windows_path(@event), params: {
      window_id: students.id, selected: [ "#{@person.id}:#{@person.lock_version}" ]
    }
    post open_event_arrival_window_path(@event, staff)
    post open_event_arrival_window_path(@event, students)
    assert_equal staff, @event.reload.current_arrival_window
    get event_accountability_path(@event)
    assert_select "li[data-attendee]", count: 2
    get live_event_accountability_path(@event), params: { window: "all" }
    assert_select "li[data-attendee]", count: 3
    get review_event_accountability_path(@event)
    assert_select "input[name='no_show_ids[]']", count: 2
    post finish_event_accountability_path(@event), params: {
      review_revision: @event.arrival_revision, no_show_ids: [ @person.id ]
    }
    assert @event.reload.in_processing?
    get event_attendee_path(@event, @person)
    assert_includes response.body, "Expected during Students"
    move("drop_off")
    assert_equal staff, @person.reload.arrived_window
    assert_match(/Wrong window.*Students/, @person.movements.sole.arrival_note)
    get event_accountability_path(@event), params: { window: "all" }
    assert_select "li[data-attendee] p", text: "Expected · Students", count: 1
    assert_select "li[data-attendee] p", text: /outside assigned window/, count: 1
    move("sign_in", verified: "1")
    assert_equal "present", @person.reload.status
    assert_equal students, @person.arrival_window
    get live_event_accountability_path(@event), params: { window: "all", status: "wrong_window" }
    assert_select "li[data-attendee]", count: 3
    assert_select "li[data-attendee] p", text: /outside assigned window/, count: 0
    assert_select "li[data-attendee] p", text: "Expected · Students", count: 0
    assert_select "[data-filter=wrong_window], option[value=wrong_window]", count: 0
    post finish_event_accountability_path(@event), params: { review_revision: @event.arrival_revision, no_show_ids: [ lead.id ] }
    assert_equal "absent", lead.reload.status
    assert staff.reload.closed_at
    post open_event_arrival_window_path(@event, students)
    assert_equal students, @event.reload.current_arrival_window
  end

  test "direct sign-in outside the assigned window is allowed and annotated" do
    staff = @event.arrival_windows.create!(name: "Friday staff")
    students = @event.arrival_windows.create!(name: "Saturday students")
    @person.update!(arrival_window: students)
    post open_event_arrival_window_path(@event, staff)
    move("sign_in", verified: "1")
    assert_equal "present", @person.reload.status
    assert_equal staff, @person.arrived_window
    assert_includes @person.movements.sole.arrival_note, "Wrong window · expected Saturday students"
    get event_attendee_path(@event, @person)
    assert_includes response.body, "Arrived during Friday staff"
  end

  test "staff can flag a late arrival but cannot manage windows or bulk assign" do
    window = @event.arrival_windows.create!(name: "Sunday")
    @person.update!(arrival_window: window)
    post open_event_arrival_window_path(@event, window)
    @event.update!(activity_director: @lead)
    @event.staff_assignments.create!(person: @operator)
    get event_arrival_windows_path(@event)
    assert_response :forbidden
    patch assign_event_arrival_windows_path(@event), params: { window_id: "none", selected: [ "#{@person.id}:0" ] }
    assert_response :forbidden
    patch late_event_attendee_path(@event, @person), params: {
      expected_late: "1", late_note: "Around 1500", revision: @person.lock_version
    }
    assert @person.reload.expected_late?
    get live_event_accountability_path(@event), params: { status: "late" }
    assert_includes response.body, "Around 1500"
    @event.update!(activity_director: @operator)
    get review_event_accountability_path(@event)
    assert_select "input[name='no_show_ids[]']", count: 0
    post finish_event_accountability_path(@event), params: { review_revision: @event.reload.arrival_revision, no_show_ids: [ @person.id ] }
    assert_equal "expected", @person.reload.status
    move("sign_in", verified: "1")
    assert_equal "present", @person.reload.status
    assert_not @person.expected_late?
    assert_includes @person.movements.sole.arrival_note, "Around 1500"
  end

  test "pagination follows roster-wide filters and sorting while totals and export stay complete" do
    27.times do |i|
      person = Person.create!(local_name: "Alex Example", capid: (100 + i).to_s)
      @event.attendees.create!(person: person, name: "Old", assignment: "Old", location: "Gym", student: false, cadet: false,
        status: i.even? ? "present" : "arrived")
    end
    get event_accountability_path(@event)
    assert_select "button[type=button]", text: "Scan with camera"
    assert_select "li[data-attendee]", count: 25
    assert_includes response.body, "30 attendees"
    options = { sort: "capid", direction: "desc", page: 2, limit: 10, attendee_search: "Gym Alex", status: "present" }
    get live_event_accountability_path(@event), params: options
    assert_select "li[data-attendee]", count: 4
    assert_match(/106/, css_select("li[data-attendee]").first.text)
    assert_includes response.body, "11–14 of 14"
    assert_includes response.body, "30 attendees"
    get live_event_accountability_path(@event), params: options.merge(page: 900, attendee_search: "126")
    assert_select "li[data-attendee]", count: 1
    assert_select "[data-page='1']"
    get live_event_accountability_path(@event), params: options.merge(group: "student")
    assert_select "li[data-attendee]", count: 0
    assert_includes response.body, "No matching attendees"
    get report_event_accountability_path(@event), params: options
    assert_equal 31, CSV.parse(response.body).size
  end

  test "snapshot counts each person once, preserves evidence and only adds on request" do
    assert_equal 3, @event.attendees.count
    lead = @event.attendees.find_by!(person: @lead)
    assert lead.cadet?
    assert_includes lead.assignment, "Instructor"
    assert_includes lead.assignment, "Commander"
    assert_equal "L", @person.shirt_size
    assert_equal @user.id, @person.versions.first.whodunnit
    @student.destroy!
    @alternate.update!(slotted: true)
    assert_no_difference "Attendee.count" do
      post snapshot_event_accountability_path(@event)
      assert flash[:alert]
    end
    get additions_event_accountability_path(@event)
    assert_response :success
    assert_difference "Attendee.count" do
      post add_event_accountability_path(@event), params: { person_id: @alternate.person_id }
    end
    assert_equal "C/Amn Alex Example", @person.reload.name
  end

  test "sign in opens verification for existing travelers after processing starts" do
    @person.update_column(:status, "transit") # Existing record from before shuttle tracking was retired.
    get event_attendee_path(@event, @person)
    assert_select "form#sign-in", count: 0
    post start_event_accountability_path(@event)
    get event_accountability_path(@event), params: { status: "arrived" }
    assert_select "[data-filter=transit], option[value=transit]", count: 0
    assert_not_includes response.body, "In transit"
    assert_select "[data-filter=arrived] strong", text: "1"
    assert_select "a[href=?]", event_attendee_path(@event, @person), text: "Sign in"
    get event_attendee_path(@event, @person)
    assert_select "a[target=_blank]", text: "Print Sign-In Checklist"
    assert_select "a[target=_blank]", text: "Print Luggage Tags"
    assert_select "input[name=copies]", count: 0
    assert_select "form#sign-in input[name=verified][required]"
    assert_select "form#sign-in input[type=submit][value=?]", "Sign in"
    assert_select "input[value=shuttle]", count: 0
    move("sign_in", verified: "1")
    assert_equal "present", @person.reload.status
  end

  test "signing in directly prevents both stale and newly submitted drop-offs" do
    post start_event_accountability_path(@event)
    revision = @person.reload.lock_version
    move("sign_in", verified: "1")
    get event_attendee_path(@event, @person)
    assert_select "input[value=drop_off]", count: 0
    assert_no_difference "AttendeeMovement.count" do
      move("drop_off", revision: revision)
      move("drop_off")
    end
    assert_equal "present", @person.reload.status
  end

  test "drop-off accepts a blank location and still records the arrival" do
    post start_event_accountability_path(@event)
    get event_attendee_path(@event, @person)
    assert_select "[data-controller=attendee-profile] form#drop-off input.accountability-button[value=?]", "Record drop-off"
    assert_select "input[value=drop_off]", count: 1
    assert_select "form#drop-off input[name=location]:not([required])"
    move("drop_off", location: "  ")
    assert_equal "arrived", @person.reload.status
    assert_equal "Drop-off", @person.location
    assert_equal "Drop-off", @person.movements.sole.location
    get event_attendee_path(@event, @person)
    assert_select "form#drop-off", count: 0
    assert_select "form#sign-in"
    assert_no_difference("AttendeeMovement.count") { move("drop_off") }
    move("relocate", location: "")
    assert_equal "Drop-off", @person.reload.location
  end

  test "only final sign-out allows an unspecified destination" do
    sign_in_student
    get event_attendee_path(@event, @person)
    assert_select "form:has(input[value=sign_out]) input[name=location]:not([required])"
    assert_select "form:has(input[value=leave]) input[name=location][required]"
    move("leave", minutes: "10", responsible_party: "Escort", location: " ")
    assert_equal "present", @person.reload.status
    move("sign_out", responsible_party: "Guardian", location: " ")
    assert_equal "departed", @person.reload.status
    assert_equal "Destination not provided", @person.location
    assert_equal @person.location, @person.movements.find_by!(action: "sign_out").location
  end

  test "attendee page is ready for the next scan after sign-in" do
    sign_in_student
    follow_redirect!
    assert_select "form[action=?] input[name=scan_code][autofocus]", scan_event_accountability_path(@event)
    assert_select "[data-controller=barcode-camera] dialog input[type=file]:not([name])"
    post scan_event_accountability_path(@event), params: { scan_code: @lead.capid }
    assert_redirected_to event_attendee_path(@event, @event.attendees.find_by!(person: @lead))
    follow_redirect!
    assert_select "input[name=scan_code][autofocus]", count: 1
  end

  test "scanning is read only, sign-in requires verification and stale movement forms cannot overwrite a transfer" do
    post scan_event_accountability_path(@event), params: { scan_code: " 002 " }
    assert_redirected_to event_attendee_path(@event, @person)
    move("sign_in", verified: "1")
    assert_equal "expected", @person.reload.status
    move("drop_off")
    assert_equal "expected", @person.reload.status
    post start_event_accountability_path(@event)
    move("drop_off")
    stale = @person.reload.lock_version
    move("shuttle", responsible_party: "Driver", location: "Shuttle 2")
    assert_equal "arrived", @person.reload.status
    move("relocate", location: "Welcome desk")
    move("relocate", revision: stale)
    assert_equal "Welcome desk", @person.reload.location
    move("sign_in")
    assert_nil @person.reload.signed_in_at
    move("sign_in", verified: "1")
    assert_equal "present", @person.reload.status
    assert_equal %w[drop_off relocate sign_in], @person.movements.order(:created_at).pluck(:action)
    get label_event_attendee_path(@event, @person, kind: "checklist")
    assert_select "article.checklist", count: 1
    get label_event_attendee_path(@event, @person, kind: "luggage", copies: 3)
    assert_select "article.luggage", count: 1
    assert_select "canvas[data-format=datamatrix][data-capid=?]", @person.capid
  end

  test "sample labels use only fictional attendee details and require current print access" do
    get test_print_path
    assert_response :success
    assert_select "a[href=?]", test_print_path
    get test_label_path(@event, :luggage)
    assert_response :success
    assert_select "canvas[data-capid='123456'][data-format=datamatrix]"
    assert_select ".name", "Sample, Alex"
    assert_select "strong", "TEST"
    assert_not_includes response.body, @lead.capid

    @event.update!(activity_director: @lead)
    @event.event_permission_grants.destroy_all
    @event.staff_assignments.create!(person: @operator, title: "Helper", access_approved: true)
    get test_print_path
    assert_response :forbidden
    grant = @event.event_permission_grants.create!(recipient: "person:#{@operator.id}", capability: "print", coverage: "event")
    get test_print_path
    assert_response :success
    get test_label_path(@event, :checklist)
    assert_response :success
    grant.destroy!
    get test_label_path(@event, :checklist)
    assert_response :forbidden
  end

  test "event admins can configure the two barcode types independently" do
    @operator.role_assignments.create!(role: "admin", scope_type: "global")
    get edit_event_path(@event)
    assert_select "legend", "Barcode types"
    assert_select "#event_checklist_barcode_type option", count: 5
    assert_select "#event_luggage_barcode_type option", count: 5
    patch event_path(@event), params: { event: { checklist_barcode_type: "code39", luggage_barcode_type: "code93",
      luggage_bar_height_mm: 14, checklist_matrix_version: "18x18", checklist_qr_level: "Q" } }
    assert_redirected_to event_path(@event)
    assert_equal "code39", @event.reload.checklist_barcode_type
    assert_equal "code93", @event.luggage_barcode_type
    assert_equal 14, @event.luggage_bar_height_mm
    assert_equal 9, @event.checklist_bar_height_mm
    assert_equal "18x18", @event.checklist_matrix_version
    assert_equal "Q", @event.checklist_qr_level
    assert_not @event.update(checklist_square_mm: 100, luggage_qr_level: "X")
  end

  test "cadet cadre labels prefer assigned organizations and otherwise show distinct departments" do
    lead = @event.attendees.find_by!(person: @lead)
    commander = @event.staff_assignments.find_by!(title: "Commander")
    commander.update!(department: "Support")
    @event.staff_assignments.find_by!(title: "Instructor").update!(manager: commander)
    @event.staff_assignments.create!(person: @lead, title: "Assistant", department: "Training")
    squadron = @event.event_organizations.create!(name: "158th Training Squadron")
    flight = @event.event_organizations.create!(name: "Alpha Flight", parent: squadron)

    %w[checklist luggage].each do |kind|
      commander.update!(event_organization: nil)
      get label_event_attendee_path(@event, lead, kind: kind)
      assert_select ".organization", count: 2
      assert_select ".organization", "Support"
      assert_select ".organization", "Training"
      commander.update!(event_organization: squadron)
      get label_event_attendee_path(@event, lead, kind: kind)
      assert_select ".organization", count: 1
      assert_select ".organization", "158th Training Squadron"

      commander.update!(event_organization: flight)
      get label_event_attendee_path(@event, lead, kind: kind)
      assert_select ".organization", "Alpha Flight, 158th Training Squadron"
    end
    assert_nil lead.reload.organization
  end

  test "cadre printouts and dashboard use current grade, title and department" do
    lead = @event.attendees.find_by!(person: @lead)
    @lead.update!(local_rank: "C/Maj", local_name: "New Name")
    @event.staff_assignments.find_by!(title: "Commander").update!(title: "First Sergeant", department: "Operations")
    get event_accountability_path(@event)
    assert_select "a", "C/Maj New Name"
    assert_includes response.body, "First Sergeant · Operations"
    get label_event_attendee_path(@event, lead, kind: "luggage")
    assert_select ".title", /First Sergeant/
    assert_select ".name", "C/Maj New Name"
    assert_select ".organization", "Operations"
  end

  test "current student information drives verification, reports, scans and printing without overwriting history" do
    post start_event_accountability_path(@event)
    get event_attendee_path(@event, @person)
    assert_select "form#sign-in[action=?]", move_event_attendee_path(@event, @person.id)
    revision = css_select("input[name=profile_revision]").first["value"]
    unit = @event.event_organizations.create!(name: "Bravo", student_assignable: true)
    @student.update!(event_organization: unit, shirt_size_override: "XL", first_name: "Jordan", unit: "New unit")
    @student.person.update!(capid: "004")
    move("sign_in", verified: "1", profile_revision: revision)
    assert_nil @person.reload.signed_in_at
    assert_match(/details changed/, flash[:alert])
    post scan_event_accountability_path(@event), params: { scan_code: "002" }
    assert_redirected_to event_accountability_path(@event)
    post scan_event_accountability_path(@event), params: { scan_code: "004" }
    assert_redirected_to event_attendee_path(@event, @person)
    get event_attendee_path(@event, @person, details: 1)
    assert_select "h1", "C/Amn Jordan Example"
    assert_select "p", "T-shirt XL"
    assert_select "p", "Bravo"
    get live_event_accountability_path(@event)
    assert_select "a", "C/Amn Jordan Example"
    get report_event_accountability_path(@event)
    assert_includes response.body, "C/Amn Jordan Example,004,Student,Bravo"
    get label_event_attendee_path(@event, @person, kind: "checklist")
    assert_select ".name", "C/Amn Example, Jordan"
    assert_select ".shirt b", "XL"
    assert_select "canvas[data-capid='004']"
    assert_equal "L", @person.reload.shirt_size
    @student.destroy!
    get event_attendee_path(@event, @person)
    assert_select "footer .disclosure", count: 1
    assert_includes response.body, "Registration missing"
    assert_select "p", text: "Bravo", count: 0
  end

  test "labels preserve separate assignments and all levels regardless of unit names" do
    operations = @event.event_organizations.create!(name: "Operations")
    training = @event.event_organizations.create!(name: "Training", parent: operations)
    juliet = @event.event_organizations.create!(name: "Juliet", parent: training, student_assignable: true)
    support = @event.event_organizations.create!(name: "Support")
    supply = @event.event_organizations.create!(name: "Supply", parent: support)
    @student.update!(event_organization: juliet)
    @event.staff_assignments.create!(person: @student.person, event_organization: supply)
    get label_event_attendee_path(@event, @person, kind: "luggage")
    assert_select ".organization", count: 2
    assert_select ".organization", "Juliet, Training, Operations"
    assert_select ".organization", "Supply, Support"
  end

  test "label formats are selected independently and preserve the CAPID" do
    squadron = @event.event_organizations.create!(name: "161st Training Squadron")
    flight = @event.event_organizations.create!(name: "Juliet Flight", parent: squadron, student_assignable: true)
    @student.update!(event_organization: flight)
    @event.update!(checklist_barcode_type: "code93", luggage_barcode_type: "qrcode")
    get label_event_attendee_path(@event, @person, kind: "checklist")
    assert_select ".disclosure", count: 0
    assert_select "canvas[data-format=code93][data-capid='002']"
    assert_select ".name", "C/Amn Example, Alex"
    assert_select ".organization", "Juliet Flight, 161st Training Squadron"
    assert_select "li", count: 7
    get label_event_attendee_path(@event, @person, kind: "luggage")
    assert_select ".disclosure", count: 0
    assert_select "canvas[data-format=qrcode][data-capid='002']"
    assert_select ".organization", "Juliet Flight, 161st Training Squadron"
    assert_select ".housing", "Dorm: TBD / Room: TBD"
    get label_event_attendee_path(@event, @event.attendees.find_by!(person: @operator), kind: "luggage")
    assert_select ".organization", count: 0
    assert_select "canvas", count: 0
    assert_not @event.update(luggage_barcode_type: "invalid")
  end

  test "attendance tracks unconfirmed people, authorized trips, overdue returns and check history" do
    sign_in_student
    post check_event_accountability_path(@event), params: { name: "Dinner" }
    check = @event.attendance_checks.sole
    assert_equal "pending", check.entries.sole.status
    post check_event_accountability_path(@event), params: { name: "Duplicate" }
    assert_equal 1, @event.attendance_checks.count
    move("leave", minutes: "10")
    assert_equal "present", @person.reload.status
    move("leave", minutes: "10", responsible_party: "Escort", location: "Town")
    assert_equal "away", check.entries.reload.sole.status
    travel 11.minutes do
      get live_event_accountability_path(@event)
      assert_includes response.body, "OVERDUE"
      move("return")
    end
    assert_nil @person.reload.return_due_at
    assert_equal "pending", check.entries.reload.sole.status
    post confirm_event_accountability_path(@event), params: { scan_code: "002", location: "Dining hall", check_id: check.id }
    assert_equal "confirmed", check.entries.reload.sole.status
    assert_equal "Dining hall", @person.reload.location
    assert_no_difference "AttendeeMovement.count" do
      post confirm_event_accountability_path(@event), params: { scan_code: "002", location: "Duplicate", check_id: check.id }
      assert flash[:alert]
    end
    post close_event_accountability_path(@event), params: { check_id: check.id }
    assert check.reload.closed_at
    post check_event_accountability_path(@event), params: { name: "Lights out" }
    latest = @event.attendance_checks.find_by!(closed_at: nil)
    post confirm_event_accountability_path(@event), params: { attendee_id: @person.id, check_id: check.id, location: "Old scan" }
    assert_equal "pending", latest.entries.sole.status
    get report_event_accountability_path(@event, check_id: check.id)
    assert_includes response.body, "confirmed"
    move("sign_out", responsible_party: "Guardian")
    assert_equal "departed", latest.entries.reload.sole.status
  end

  test "new arrivals join the current check and a closed check retains unresolved names" do
    post start_event_accountability_path(@event)
    move("drop_off")
    post check_event_accountability_path(@event), params: { name: "First formation" }
    check = @event.attendance_checks.sole
    @person = @event.attendees.find_by!(person: @lead)
    move("drop_off")
    assert_equal 2, check.entries.where(status: "pending").count
    post close_event_accountability_path(@event), params: { check_id: check.id }
    move("sign_out", responsible_party: "Guardian")
    assert_equal 2, check.entries.where(status: "pending").count
    get live_event_accountability_path(@event), params: { checks: 1 }
    assert_select "button[data-filter=pending]", text: "2 unconfirmed"
  end

  test "checks have a dedicated live roster and deletion keeps check-in history" do
    sign_in_student
    post check_event_accountability_path(@event), params: { name: "Dinner" }
    assert_redirected_to checks_event_accountability_path(@event)
    check = @event.attendance_checks.sole
    get event_accountability_path(@event)
    assert_select "a[href=?]", checks_event_accountability_path(@event), text: "Attendance checks"
    assert_select "#presence-form, button[data-filter=pending], option[value=pending]", count: 0
    get checks_event_accountability_path(@event)
    assert_select "#presence-form [data-controller=barcode-camera] video[playsinline]"
    assert_select "#presence-form button[type=button]", text: "Scan with camera"
    assert_select "li[data-attendee]", count: 1
    assert_select "button", text: "Delete check"
    post confirm_event_accountability_path(@event), params: { scan_code: "002", location: "Dinner", check_id: check.id }
    assert_redirected_to checks_event_accountability_path(@event)
    post close_event_accountability_path(@event), params: { check_id: check.id }
    post check_event_accountability_path(@event), params: { name: "Formation" }
    get checks_event_accountability_path(@event, check_id: check.id)
    assert_select "a", text: "Download check CSV"
    delete delete_check_event_accountability_path(@event), params: { check_id: check.id }
    assert_redirected_to checks_event_accountability_path(@event)
    assert_equal "Formation", @event.attendance_checks.reload.sole.name
    assert_empty AttendanceEntry.where(attendance_check_id: check.id)
    get event_attendee_path(@event, @person)
    assert_includes response.body, "Check in · Dinner"
    get checks_event_accountability_path(@event, check_id: check.id)
    assert_redirected_to checks_event_accountability_path(@event)
  end

  test "in-processing reviews and bulk marks only people who have not arrived" do
    post start_event_accountability_path(@event)
    lead = @event.attendees.find_by!(person: @lead)
    get review_event_accountability_path(@event)
    assert_select "input[name='no_show_ids[]']", count: 3
    stale = css_select("input[name=review_revision]").first["value"]
    move("drop_off")
    post finish_event_accountability_path(@event), params: { review_revision: stale, no_show_ids: [ @person.id, lead.id ] }
    assert @event.reload.in_processing?
    assert_equal "expected", lead.reload.status
    get review_event_accountability_path(@event)
    assert_select "input[name='no_show_ids[]']", count: 2
    assert_includes response.body, "Arrived but not signed in"
    revision = css_select("input[name=review_revision]").first["value"]
    post finish_event_accountability_path(@event), params: { review_revision: revision, no_show_ids: [ lead.id ] }
    assert_equal "active", @event.reload.accountability_phase
    assert_equal "absent", lead.reload.status
    assert_equal "no_show", lead.movements.sole.action
    assert_equal @user, lead.movements.sole.user
    assert_equal "expected", @event.attendees.find_by!(person: @operator).status
    move("sign_in", verified: "1")
    assert_equal "present", @person.reload.status
    post transition_event_accountability_path(@event), params: { from: "active", to: "in_processing" }
    assert @event.reload.in_processing?
    @person = lead
    move("sign_in", verified: "1")
    assert_equal "present", lead.reload.status
  end

  test "logistics includes eligible students before snapshot but excludes alternates and unrelated attendees" do
    event = Event.create!(name: "Early issue", organization: @event.organization, activity_director: @operator)
    student = @student.dup
    student.update!(event: event)
    @alternate.dup.update!(event: event)
    assert_empty event.attendees
    get event_logistics_path(event), params: { person_search: "Alex" }
    assert_select "a[href=?]", event_logistics_path(event, person_id: student.person_id)
    assert_select "a[href=?]", event_logistics_path(event, person_id: @alternate.person_id), count: 0
    get event_logistics_path(event), params: { attendee_id: @person.id }
    assert_response :forbidden
    get event_logistics_path(event), params: { person_id: @alternate.person_id }
    assert_response :forbidden
  end

  test "logistics supports non-attendees before roster creation and after accountability closes" do
    event = Event.create!(name: "Other camp", organization: @event.organization, activity_director: @operator)
    driver = Person.create!(local_name: "Casey Driver", capid: "09001")
    get event_logistics_path(event), params: { person_search: "Casey Driver" }
    assert_includes response.body, "No matching people."
    event.event_permission_grants.create!(recipient: "person:#{@operator.id}", capability: "equipment_directory", coverage: "event")
    get event_logistics_path(event), params: { person_search: "Casey Driver" }
    assert_select "a", text: "Casey Driver · CAPID 09001"
    params = { person_id: driver.id, equipment_issue: { item: "Van 17", quantity: 1, returnable: "1" } }
    assert_no_difference "Attendee.count" do
      post issue_event_logistics_path(event), params: params
    end
    issue = event.equipment_issues.sole
    assert_equal driver, issue.person
    post snapshot_event_accountability_path(event)
    post start_event_accountability_path(event)
    post finish_event_accountability_path(event), params: { review_revision: event.reload.arrival_revision }
    assert_equal "active", event.reload.accountability_phase
    post transition_event_accountability_path(event), params: { from: "active", to: "out_processing" }
    post transition_event_accountability_path(event), params: { from: "out_processing", to: "closed" }
    assert event.reload.accountability_closed?
    assert_not event.attendees.exists?(person: driver)
    get event_logistics_path(event), params: { person_id: driver.id }
    assert_select "input[type=submit][value=?]", "Issue item"
    post receive_event_logistics_path(event), params: { person_id: driver.id, issue_id: issue.id }
    assert_equal @user, issue.reload.returned_by
    assert_difference "EquipmentIssue.count" do
      post issue_event_logistics_path(event), params: params
    end
    assert_empty @event.equipment_issues
  end

  test "logistics issues and returns are attributable and attendees can depart with equipment due" do
    sign_in_student
    post issue_event_logistics_path(@event), params: {
      attendee_id: @person.id, equipment_issue: { item: "Radio", quantity: 1, returnable: "1" }
    }
    assert_redirected_to event_logistics_path(@event, attendee_id: @person.id)
    issue = @person.equipment_issues.sole
    assert_equal @user, issue.user

    get event_attendee_path(@event, @person)
    assert_select "h2", text: "Equipment and supplies", count: 0
    get report_event_accountability_path(@event)
    refute_includes CSV.parse(response.body).first, "Outstanding equipment"
    get event_logistics_path(@event, attendee_id: @person.id)
    assert_select "h2", text: "Equipment and supplies"
    assert_select "button", text: "Record return"

    move("sign_out")
    assert_nil @person.reload.signed_out_at
    move("sign_out", responsible_party: "Guardian", location: "Home")
    assert @person.reload.signed_out_at
    assert_equal "departed", @person.status
    assert issue.reload.outstanding?
    post receive_event_logistics_path(@event), params: { attendee_id: @person.id, issue_id: issue.id }
    assert_equal @user, issue.reload.returned_by
    move("sign_in", verified: "1")
    assert_equal "departed", @person.reload.status
  end

  test "director can override an arrival and a final departure with verification and a reason" do
    @event.update!(accountability_phase: "active")
    @person.update!(expected_late: true, late_note: "After work")
    get event_attendee_path(@event, @person)
    assert_select "form#sign-in input[name=reason][required]"
    assert_select "button", text: "Approve one sign-in"
    assert_no_difference "AttendeeMovement.count" do
      move("sign_in", verified: "1")
      move("sign_in", exception: "override", reason: "Extra shift")
      move("sign_in", exception: "override", verified: "1", reason: " ")
      move("sign_in", exception: "override", verified: "1", reason: "Extra shift", profile_revision: "old")
    end
    move("sign_in", exception: "override", verified: "1", reason: "Extra shift")
    assert_equal "present", @person.reload.status
    refute @person.expected_late?
    assert_includes @person.movements.sole.arrival_note, "Extra shift"
    assert_includes @person.movements.sole.arrival_note, "After work"
    first_sign_in = @person.signed_in_at
    post check_event_accountability_path(@event), params: { name: "Dinner" }
    entry = @person.attendance_entries.sole
    move("sign_out", responsible_party: "Self")
    assert_equal "departed", entry.reload.status
    travel 1.minute do
      move("sign_in", exception: "override", verified: "1", reason: "Called back")
    end
    assert_equal "present", @person.reload.status
    assert_nil @person.signed_out_at
    assert_operator @person.signed_in_at, :>, first_sign_in
    assert_equal "pending", entry.reload.status
    assert_equal %w[sign_in sign_out sign_in], @person.movements.order(:created_at).pluck(:action)
    get event_attendee_path(@event, @person)
    assert_includes response.body, "Return after final sign-out · Override · Called back"
  end

  test "one approval delegates only this attendee to a sign-in operator and can be revoked" do
    @event.update!(accountability_phase: "active")
    path = sign_in_approval_event_attendee_path(@event, @person)
    approve = -> { patch path, params: { revision: @person.reload.lock_version, decision: "approve", reason: "Part time" } }
    approve.call
    assert_equal @user, @person.reload.sign_in_approved_by
    patch path, params: { revision: @person.lock_version, decision: "revoke" }
    assert_nil @person.reload.sign_in_approved_by
    approve.call
    @event.update!(activity_director: Person.create!(local_name: "Other"))
    @event.staff_assignments.create!(person: @operator)
    @event.event_permission_grants.create!(recipient: "person:#{@operator.id}", capability: "sign_in", coverage: "event")
    get event_accountability_path(@event)
    assert_select "a[href=?]", event_attendee_path(@event, @person), text: "Approved sign-in"
    get event_attendee_path(@event, @person)
    assert_select "form#sign-in input[name=exception][value=approved]"
    assert_select "button", text: "Revoke approval", count: 0
    move("sign_in", exception: "override", verified: "1", reason: "Test")
    assert_response :forbidden
    move("sign_in", exception: "approved")
    assert_equal @user, @person.reload.sign_in_approved_by
    move("sign_in", exception: "approved", verified: "1")
    assert_equal "present", @person.reload.status
    assert_nil @person.sign_in_approved_by
    assert_nil @person.sign_in_approval_reason
    assert_includes @person.movements.sole.arrival_note, "Part time"
    @person.update!(status: "departed")
    move("sign_in", exception: "approved", verified: "1")
    assert_equal "departed", @person.reload.status
    approve.call
    assert_response :forbidden
  end

  test "override requires a director or an individual grant and never reopens closed accountability" do
    @event.update!(activity_director: Person.create!(local_name: "Other"), accountability_phase: "out_processing")
    @operator.role_assignments.create!(role: "admin", scope_type: "event", event: @event)
    @event.staff_assignments.create!(person: @operator)
    move("sign_in", exception: "override", verified: "1", reason: "Pickup")
    assert_response :forbidden
    grant = @event.event_permission_grants.build(recipient: "staff", capability: "override_sign_in", coverage: "event")
    refute grant.valid?
    grant.update!(recipient: "person:#{@operator.id}")
    @operator.role_assignments.destroy_all
    %w[preparation closed].each do |phase|
      @event.update!(accountability_phase: phase)
      move("sign_in", exception: "override", verified: "1", reason: "Pickup")
      assert_equal "expected", @person.reload.status
    end
    @event.update!(accountability_phase: "out_processing")
    move("sign_in", exception: "override", verified: "1", reason: "Pickup")
    assert_equal "present", @person.reload.status
  end

  test "desk and check management require grants and setup is restricted" do
    @event.update!(activity_director: Person.create!(local_name: "Other"))
    @operator.role_assignments.create!(role: "viewer", scope_type: "event", event: @event)
    get event_accountability_path(@event)
    assert_response :forbidden
    get live_event_accountability_path(@event)
    assert_response :forbidden
    get event_logistics_path(@event)
    assert_response :forbidden
    get label_event_attendee_path(@event, @person, kind: "luggage")
    assert_response :forbidden
    post scan_event_accountability_path(@event), params: { scan_code: "002" }
    assert_response :forbidden
    position = @event.staff_assignments.create!(person: @operator)
    post start_event_accountability_path(@event)
    assert_response :forbidden
    get review_event_accountability_path(@event)
    assert_response :forbidden
    @event.update!(processing_started_at: Time.current, accountability_phase: "in_processing")
    get event_attendee_path(@event, @person)
    assert_response :success
    assert_select "form#drop-off", count: 0
    move("drop_off")
    assert_response :forbidden
    post check_event_accountability_path(@event), params: { name: "Arrival" }
    assert_response :forbidden
    %w[drop_off checks].each do |key|
      @event.event_permission_grants.create!(recipient: "person:#{@operator.id}", capability: key, coverage: "event")
    end
    get event_attendee_path(@event, @person)
    assert_select "form#drop-off"
    assert_select "form#sign-in", count: 0
    move("drop_off")
    assert_equal "arrived", @person.reload.status
    post check_event_accountability_path(@event), params: { name: "Arrival" }
    assert_equal 1, @event.attendance_checks.count
    check = @event.attendance_checks.sole
    get checks_event_accountability_path(@event)
    assert_select "button", text: "Delete check", count: 0
    delete delete_check_event_accountability_path(@event), params: { check_id: check.id }
    assert_response :forbidden
    assert check.reload
    @operator.role_assignments.create!(role: "admin", scope_type: "event", event: @event)
    delete delete_check_event_accountability_path(@event), params: { check_id: check.id }
    assert_redirected_to checks_event_accountability_path(@event)
    assert_empty @event.attendance_checks.reload
    @operator.role_assignments.find_by!(role: "admin").destroy!
    position.destroy!
    get report_event_accountability_path(@event)
    assert_response :forbidden
  end

  private
    def register(id, eligible)
      @event.students.create!(person: Person.create!(capid: id), registration_id: id, slotted: eligible,
        registration_status: eligible ? "Slotted" : "Alternate", first_name: "Alex", last_name: "Example",
        grade: "C/Amn", shirt_size: "M", shirt_size_override: "L", registration_data: "{}", registration_digest: "sample")
    end

    def sign_in_student
      post start_event_accountability_path(@event)
      move("sign_in", verified: "1")
      assert_equal "present", @person.reload.status
    end

    def move(action, **fields)
      if action == "sign_in"
        fields[:profile_revision] ||= Accountability::Roster.new(@event.reload).profile(@person.reload).revision
      end
      # Forms retain the immutable attendee ID even if the CAPID is corrected at the desk.
      post move_event_attendee_path(@event, @person.id), params: {
        revision: @person.reload.lock_version, location: "Main desk", movement: action
      }.merge(fields)
    end
end
