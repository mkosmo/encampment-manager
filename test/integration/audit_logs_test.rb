require "test_helper"

class AuditLogsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @director = Person.create!(local_name: "Director")
    @user = users(:one)
    @user.update!(person: @director, otp_required_for_login: true, otp_secret: User.generate_otp_secret)
    sign_in @user
    @unit = CAPWATCH::Organization.create!(orgid: "701", name: "Wing")
    @event = Event.create!(name: "Camp", organization: @unit, activity_director: @director)
    @other = Event.create!(name: "Elsewhere", organization: @unit, activity_director: @director)
    @outside = @other.arrival_windows.create!(name: "Other arrival")
    @path = event_audit_log_path(@event)
  end

  test "attendee updates identify the subject separately from the operator in both logs" do
    @director.role_assignments.create!(role: "admin", scope_type: "global")
    member = CAPWATCH::Member.create!(capid: "012345", rank: "Maj", name_first: "Casey", name_last: "Example")
    person = Person.create!(capwatch_member: member)
    attendee = @event.attendees.create!(person: person, name: "Old name", assignment: "Staff", student: false, cadet: false)
    PaperTrail.request(whodunnit: @user.id.to_s) { attendee.update!(status: "present") }
    [ @path, audit_log_path ].each do |path|
      get path, params: { record_id: attendee.id, operation: "update" }
      assert_select "article", text: /Director.*Updated · Attendee.*CAPID 012345 · Maj Casey Example/m
    end
    guest = @event.attendees.create!(person: @director, name: "Director", assignment: "Staff", student: false, cadet: false)
    get @path, params: { record_id: guest.id }
    assert_select "article p", text: "Director"
    assert_select "article", text: /CAPID/, count: 0
  end

  test "note audit identifies the subject and author only within current and historical note access" do
    subject = Person.create!(local_name: "Example Recipient")
    @event.staff_assignments.create!(person: subject)
    note = @event.member_notes.create!(person: subject, author: @user, classification: "general", note_text: "Confidential body")
    get @path, params: { record_id: note.id }
    assert_select "article", text: /Note for.*Example Recipient.*Author.*Director.*Classification.*General/m
    assert_select "a[href=?]", event_member_notes_path(@event, subject)
    assert_not_includes response.body, "Confidential body"

    note.update!(classification: "privileged")
    get @path, params: { record_id: note.id }
    assert_includes response.body, "General → Privileged"
    admin = Person.create!(local_name: "Other admin")
    admin.role_assignments.create!(role: "admin", scope_type: "global")
    users(:two).update!(person: admin, otp_required_for_login: true, otp_secret: User.generate_otp_secret)
    sign_in users(:two)
    get audit_log_path, params: { record_id: note.id }
    assert_includes response.body, "Restricted note details"
    assert_not_includes response.body, "Example Recipient"
    assert_not_includes response.body, "Privileged"
    assert_select "a[href=?]", event_member_notes_path(@event, subject), count: 0
  end

  test "attendance history retains names across renames and deletion even with a record filter" do
    attendee = @event.attendees.create!(person: @director, name: "Maj Example", assignment: "Staff", student: false, cadet: false)
    check = @event.attendance_checks.create!(name: "Evening roll call", user: @user)
    entry = check.entries.create!(attendee: attendee, status: "pending")
    check.update!(name: "Dinner count")
    entry.update!(user: @user, status: "confirmed", confirmed_at: Time.utc(2026, 12, 27, 19, 15))
    check.destroy!

    get @path, params: { record_id: entry.id, operation: "create" }
    assert_select "article", count: 1
    assert_includes response.body, "Evening roll call"
    assert_includes response.body, "Maj Example"
    assert_not_includes response.body, "Dinner count"
    get @path, params: { record_id: entry.id, operation: "update" }
    assert_includes response.body, "Dinner count"
    assert_includes response.body, "Maj Example"
    assert_includes response.body, "27 Dec 2026 19:15:00 UTC"
    assert_includes response.body, "pending → confirmed"
    get @path, params: { record_id: entry.id, operation: "destroy" }
    assert_includes response.body, "Dinner count → —"
    assert_includes response.body, "Director → —"
    assert_includes response.body, "Maj Example → —"
    assert_not_includes response.body, "— → —"
  end

  test "Devise history identifies the account separately from the actor and explains resets" do
    @director.role_assignments.create!(role: "admin", scope_type: "global")
    account = users(:two)
    account.update!(person: Person.create!(local_name: "Account holder"), failed_attempts: 2, remember_created_at: Time.current)
    PaperTrail.request(whodunnit: nil) do
      account.update!(failed_attempts: 0, remember_created_at: nil, sign_in_count: 1, current_sign_in_at: Time.current,
        current_sign_in_ip: "192.0.2.1")
    end
    get audit_log_path, params: { kind: "User", record_id: account.id }
    assert_select "article", text: /Unattributed.*Account · Account holder.*Failed sign-in counter reset.*2 → 0/m
    assert_includes response.body, "Successful sign-in · total"
    assert_includes response.body, "Remember me cleared"
    assert_not_includes response.body, "192.0.2.1"
    assert_not_includes response.body, account.email
  end

  test "audit displays calendar dates and UTC time changes without expanding timestamps into arrays" do
    @event.update!(start_date: Date.new(2026, 12, 27), end_date: Date.new(2027, 1, 3), training_edition: TrainingEdition.baseline)
    session = @event.training_sessions.create!(title: "Training", codes: %w[L8A L8D],
      starts_at: Time.utc(2027, 1, 3, 17), ends_at: Time.utc(2027, 1, 3, 17, 30))
    session.update!(starts_at: Time.utc(2027, 1, 3, 17, 15))
    get @path, params: { record_id: session.id }
    assert_includes response.body, "03 Jan 2027 17:00:00 UTC → 03 Jan 2027 17:15:00 UTC"
    assert_includes response.body, "— → 03 Jan 2027 17:30:00 UTC"
    assert_includes response.body, "— → L8D"
    get @path, params: { record_id: @event.id }
    assert_includes response.body, "— → 27 Dec 2026"
  end

  test "directors see event history including deleted objects and safe changes only" do
    PaperTrail.request(whodunnit: @user.id.to_s) do
      @event.update!(name: "New camp", registration_zone_url: "https://example.org/private-value")
      @window = @event.arrival_windows.create!(name: "Early")
      @window.destroy!
      attendee = @event.attendees.create!(person: @director, name: "Private name", assignment: "Staff", student: false, cadet: false)
      @movement = attendee.movements.create!(action: "sign_in", location: "Private location", user: @user)
    end
    get @path
    assert_response :success
    assert_includes response.body, "Camp → New camp"
    assert_includes response.body, @movement.id
    assert_not_includes response.body, @outside.id
    assert_not_includes response.body, "private-value"
    assert_not_includes response.body, "Private location"
    get @path, params: { operation: "destroy", actor: @user.id, kind: "ArrivalWindow" }
    assert_select "article", count: 1, text: /Director.*Deleted.*#{@window.id}/m
    get audit_log_path
    assert_response :forbidden
  end

  test "site log resolves the event for nested changes and filters dates in UTC" do
    @director.role_assignments.create!(role: "admin", scope_type: "event", event: @event)
    attendee = @event.attendees.create!(person: @director, name: "Snapshot", assignment: "Staff", student: false, cadet: false)
    travel_to Time.utc(2026, 12, 29, 23, 59) do
      attendee.movements.create!(action: "sign_in", location: "Private location", user: @user)
    end
    get audit_log_path, params: { kind: "AttendeeMovement", from: "2026-12-29", through: "2026-12-29" }
    assert_select "article", count: 1, text: /Camp/
    get audit_log_path, params: { kind: "AttendeeMovement", from: "2026-12-30" }
    assert_select "article", count: 0
  end

  test "event permission is separate from site access" do
    person = Person.create!(local_name: "Auditor")
    staff = users(:two)
    staff.update!(person: person)
    @event.event_permission_grants.where(recipient: "staff").destroy_all
    @event.staff_assignments.create!(person: person, access_approved: true)
    sign_in staff
    get @path
    assert_response :forbidden
    @event.event_permission_grants.create!(capability: "audit_log", recipient: "person:#{person.id}", coverage: "event")
    get @path
    assert_response :success
    assert_not EventPolicy.new(staff, @event).accountability?
    get event_audit_log_path(@other)
    assert_response :forbidden
    get audit_log_path
    assert_response :forbidden
  end

  test "site audit respects admin scopes and filters before pagination" do
    @director.role_assignments.create!(role: "admin", scope_type: "event", event: @event)
    26.times { |i| @event.arrival_windows.create!(name: "Window #{i}") }
    get audit_log_path, params: { kind: "ArrivalWindow", sort: "oldest" }
    assert_response :success
    assert_select "article", count: 25
    assert_select "a", text: "Next"
    get audit_log_path, params: { kind: "ArrivalWindow", sort: "oldest", page: "2" }
    assert_select "article", count: 1
    assert_not_includes response.body, @outside.id
    get audit_log_path, params: { camp: @other.id }
    assert_response :forbidden
    @director.role_assignments.create!(role: "admin", scope_type: "organization", orgid: @unit.orgid)
    role = Person.create!(local_name: "Test").role_assignments.create!(role: "viewer", scope_type: "organization", orgid: @unit.orgid)
    role.destroy!
    get audit_log_path, params: { record_id: role.id, operation: "destroy" }
    assert_select "article", count: 1
    get audit_log_path, params: { record_id: @outside.id }
    assert_select "article", count: 1
    @director.role_assignments.create!(role: "admin", scope_type: "global")
    get audit_log_path, params: { kind: "User" }
    assert_response :success
    assert_select "article", minimum: 1
    assert_not_includes response.body, @user.email
  end
end
