require "test_helper"

class MemberNotesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @director = Person.create!(local_name: "Director")
    @staff = Person.create!(local_name: "Staff", capid: "712345")
    @member = CAPWATCH::Member.create!(capid: @staff.capid, record_type: "CADET")
    @admin = users(:one)
    @admin.update!(person: @director)
    @operator = users(:two)
    @operator.update!(person: @staff)
    unit = CAPWATCH::Organization.create!(orgid: "345", name: "Test Wing")
    @event = Event.create!(name: "Summer", organization: unit, activity_director: @director)
    @flight = @event.event_organizations.create!(name: "Alpha", student_assignable: true)
    @event.staff_assignments.create!(person: @staff, event_organization: @flight)
    @student = Person.create!(capid: "812345")
    @event.students.create!(person: @student, registration_id: "101", registration_status: "Slotted",
      first_name: "A", last_name: "Student", event_organization: @flight, registration_data: "{}", registration_digest: "test")
    @path = event_member_notes_path(@event, @student)
    sign_in @admin
  end

  test "editing requires a grant and current visibility and records the editor without changing the author" do
    @event.event_permission_grants.destroy_all
    note = @event.member_notes.create!(person: @student, author: @admin, classification: "general", note_text: "Original")
    path = revise_event_member_note_path(@event, @student, note)
    sign_in @operator
    data = { note_text: "Corrected", revision: note.lock_version, classification: "privileged", edited_by_id: @admin.id }
    patch path, params: data
    assert_response :forbidden
    @event.event_permission_grants.create!(recipient: "person:#{@staff.id}", capability: "edit_notes", coverage: "unit")
    patch path, params: data
    assert_redirected_to @path
    assert_equal "Corrected", note.reload.note_text
    assert_equal @operator, note.edited_by
    assert_equal @admin, note.author
    assert_equal "general", note.classification
    assert_not_nil note.edited_at
    assert_equal @operator.id, note.versions.last.whodunnit
    assert_not_includes note.versions.last.changeset.keys, "note_text"
    get @path
    assert_includes response.body, "Edited by"
    patch path, params: data.merge(note_text: "Stale")
    assert_equal "Corrected", note.reload.note_text
    note.update!(classification: "privileged")
    patch path, params: data.merge(revision: note.lock_version)
    assert_response :forbidden
    @event.event_permission_grants.create!(recipient: "person:#{@staff.id}", capability: "privileged_notes", coverage: "event")
    patch path, params: data.merge(revision: note.lock_version)
    assert_response :forbidden
    get @path
    assert_not_includes response.body, "Corrected"
    assert_not_includes response.body, "Edited by"
  end

  test "event-wide notes access includes other units without exposing restricted notes or attendance" do
    @event.event_permission_grants.destroy_all
    @event.event_permission_grants.create!(recipient: "person:#{@staff.id}", capability: "member_notes", coverage: "event")
    @event.member_notes.create!(person: @director, author: @admin, classification: "senior", note_text: "Restricted text")
    sign_in @operator
    path = event_member_notes_path(@event, @director)
    post path, params: { note_text: "General text", classification: "general" }
    assert_redirected_to path
    get path
    assert_includes response.body, "General text"
    assert_not_includes response.body, "Restricted text"
    assert_not_includes response.body, "Edit note"
    get event_accountability_path(@event)
    assert_response :forbidden
  end

  test "summary limits records and classes before filtering and pagination" do
    report = event_reports_notes_path(@event)
    add = ->(person, classification, text) do
      @event.member_notes.create!(author: @admin, person: person, classification: classification, note_text: text,
        created_at: Time.utc(2026, 12, 21, 14, 30, 45))
    end
    add.call(@student, "general", "Visible entry")
    add.call(@student, "senior", "Restricted entry")
    add.call(@student, "health_services", "Health entry")
    add.call(@student, "privileged", "Private entry")
    add.call(@director, "general", "Outside flight")
    @event.event_permission_grants.destroy_all
    sign_in @operator
    get event_reports_path(@event)
    assert_select "a[href=?]", report
    get report
    assert_response :success
    assert_includes response.headers["Cache-Control"], "no-store"
    assert_select "article", count: 1
    assert_includes response.body, "Visible entry"
    assert_not_includes response.body, "Show privileged notes"
    post report, params: { classification: "privileged", note_text: "Private" }
    assert_select "article", count: 0
    post report, params: { show_privileged: "1" }
    assert_response :forbidden
    grant("health_services", "staff", "unit")
    post report, params: { classification: "health_services", person_search: "812345", author_search: "DIRECTOR",
      note_text: "health", from: "2026-12-21T14:30", until: "2026-12-21T14:30" }
    assert_select "article", text: /Health entry/, count: 1
    post report, params: { from: "2026-12-21T14:31" }
    assert_select "article", count: 0
    @event.staff_assignments.destroy_all
    get report
    assert_response :forbidden
  end

  test "summary redaction is shared with member records and hidden text cannot be searched" do
    report = event_reports_notes_path(@event)
    post @path, params: { classification: "privileged", note_text: "Sensitive phrase" }
    get report
    note = @event.member_notes.sole
    minute = note.created_at.utc.strftime("%Y-%m-%dT%H:%M")
    post report, params: { from: minute, until: minute }
    assert_select "article", text: /Privileged note redacted/
    assert_select "article p", text: note.created_at.utc.strftime("%d %b %Y %H:%M UTC")
    assert_select "article p", text: /Director/, count: 0
    assert_not_includes response.body, "Sensitive phrase"
    post report, params: { note_text: "Sensitive" }
    assert_select "article", count: 0
    post report, params: { show_privileged: "1", note_text: "Sensitive" }
    assert_select "article", text: /Sensitive phrase/
    get @path
    assert_includes response.body, "Sensitive phrase"
    patch redaction_event_member_notes_path(@event, @student), params: { show: "0" }
    get report
    assert_not_includes response.body, "Sensitive phrase"
  end

  test "notes follow a participant into accountability and keep text out of audits, labels and exports" do
    get event_roster_path(@event)
    assert_select "a[href=?]", @path
    get event_path(@event)
    assert_select "a[href=?]", event_member_notes_path(@event, @staff)
    post event_member_notes_path(@event, @staff), params: { classification: "general", note_text: "Staff record" }
    assert_response :redirect
    post @path, params: { classification: "general", note_text: "Private details <script>" }
    assert_redirected_to @path
    note = @event.member_notes.find_by!(person: @student)
    assert_equal @admin, note.author
    assert_not_includes note.note_text_before_type_cast, "Private details"
    assert_not_includes note.versions.last.object_changes.to_s, "Private details"
    assert_equal @admin.id, note.versions.last.whodunnit
    Accountability::Roster.new(@event).freeze!
    attendee = @event.attendees.find_by!(person: @student)
    get event_reports_notes_path(@event)
    assert_select "a[href=?]", event_attendee_path(@event, attendee), text: "Attendee record"
    get event_attendee_path(@event, attendee)
    assert_select "a[href=?]", @path
    assert_includes response.body, "Private details &lt;script&gt;"
    assert_not_includes response.body, "Show privileged notes"
    get @path
    assert_response :success
    assert_includes response.headers["Cache-Control"], "no-store"
    assert_includes response.body, "Private details &lt;script&gt;"
    assert_not_includes response.body, "Staff record"
    get report_event_accountability_path(@event)
    assert_not_includes response.body, "Private details"
    get label_event_attendee_path(@event, attendee, kind: "checklist")
    assert_not_includes response.body, "Private details"
  end

  test "senior access uses current CAPWATCH type and reclassification requires both classes" do
    post @path, params: { classification: "general", note_text: "Example text" }
    note = @event.member_notes.sole
    path = event_member_note_path(@event, @student, note)
    sign_in @operator
    patch path, params: { classification: "senior", revision: 0 }
    assert_response :forbidden
    @member.update!(record_type: "SENIOR")
    patch path, params: { classification: "senior", revision: 0, note_text: "Replacement" }
    assert_redirected_to @path
    assert_equal "senior", note.reload.classification
    assert_equal "Example text", note.note_text
    assert_equal @operator.id, note.versions.last.whodunnit
    assert_not_includes note.versions.last.object.to_s, "Example text"
    patch path, params: { classification: "general", revision: 0 }
    assert_equal "senior", note.reload.classification
    @member.update!(record_type: "CADET")
    get @path
    assert_not_includes response.body, "Example text"
    patch path, params: { classification: "general", revision: 1 }
    assert_response :forbidden
    assert_equal "senior", note.reload.classification
  end

  test "privileged is individual only and health services can be scoped to an organization" do
    %w[health_services senior invalid].each do |classification|
      post @path, params: { classification: classification, note_text: "Denied" }
      assert_response :forbidden
    end
    assert_raises(ActiveRecord::RecordInvalid) { grant("privileged_notes", "staff") }
    assert_raises(ActiveRecord::RecordInvalid) { grant("privileged_notes", "person:#{@staff.id}", "unit") }
    assert_raises(ActiveRecord::RecordInvalid) { @event.event_permission_sets.new.configure!("Invalid", %w[privileged_notes]) }
    post @path, params: { classification: "privileged", note_text: "Restricted content" }
    assert_redirected_to @path
    sign_in @operator
    grant("health_services", "staff", "unit")
    get @path
    assert_not_includes response.body, "Restricted content"
    post @path, params: { classification: "health_services", note_text: "Health entry" }
    assert_redirected_to @path
    post event_member_notes_path(@event, @director), params: { classification: "health_services", note_text: "Outside" }
    assert_response :forbidden
    permission = grant("privileged_notes", "person:#{@staff.id}")
    get @path
    assert_includes response.body, "Privileged note redacted"
    patch redaction_event_member_notes_path(@event, @student), params: { show: "1" }
    follow_redirect!
    assert_includes response.body, "Restricted content"
    assert_includes response.body, "Health entry"
    permission.destroy!
    get @path
    assert_not_includes response.body, "Restricted content"
    sign_in @admin
    get @path
    assert_not_includes response.body, "Health entry"
  end

  test "note permissions cannot grant member access or cross event and person boundaries" do
    other = Event.create!(name: "Winter", organization: @event.organization, activity_director: @director)
    other.staff_assignments.create!(person: @student)
    post @path, params: { classification: "general", note_text: "Summer only" }
    note = @event.member_notes.sole
    get event_member_notes_path(other, @student)
    assert_not_includes response.body, "Summer only"
    patch event_member_note_path(other, @student, note), params: { classification: "general", revision: 0 }
    assert_response :forbidden
    patch event_member_note_path(@event, @staff, note), params: { classification: "general", revision: 0 }
    assert_response :forbidden
    outsider = Person.create!(local_name: "Outsider")
    get event_member_notes_path(@event, outsider)
    assert_response :forbidden
    @event.event_permission_grants.destroy_all
    grant("privileged_notes", "person:#{@staff.id}")
    grant("health_services", "staff")
    sign_in @operator
    get event_member_notes_path(@event, @director)
    assert_response :forbidden
    post event_member_notes_path(@event, @director), params: { classification: "privileged", note_text: "No access" }
    assert_response :forbidden
    assert_equal 1, @event.member_notes.count
  end

  test "privileged access follows the director and is not inherited by other admins" do
    post @path, params: { classification: "privileged", note_text: "Director handoff" }
    assert_redirected_to @path
    @admin.update!(otp_secret: User.generate_otp_secret, otp_required_for_login: true)
    @director.role_assignments.create!(scope_type: "global", role: "admin")
    @event.update!(activity_director: @staff)
    sign_in @admin
    get @path
    assert_response :success
    assert_not_includes response.body, "Director handoff"
    sign_in @operator
    get @path
    assert_includes response.body, "Privileged note redacted"
    patch redaction_event_member_notes_path(@event, @student), params: { show: "1" }
    follow_redirect!
    assert_includes response.body, "Director handoff"
  end

  test "privileged redaction is shared across members and pages until sign-out" do
    Accountability::Roster.new(@event).freeze!
    attendee = @event.attendees.find_by!(person: @student)
    staff = @event.attendees.find_by!(person: @staff)
    first = event_attendee_path(@event, attendee)
    second = event_attendee_path(@event, staff)
    post @path, params: { classification: "privileged", note_text: "First protected text" }
    post event_member_notes_path(@event, @staff), params: { classification: "privileged", note_text: "Second protected text" }
    get first
    assert_includes response.body, "Privileged note redacted"
    assert_not_includes response.body, "First protected text"
    patch redaction_event_member_notes_path(@event, @student), params: { show: "1", source: "attendee" }
    assert_redirected_to first
    follow_redirect!
    assert_includes response.body, "First protected text"
    get second
    assert_includes response.body, "Second protected text"
    get @path
    assert_includes response.body, "First protected text"
    patch redaction_event_member_notes_path(@event, @student), params: { show: "0" }
    get second
    assert_not_includes response.body, "Second protected text"
    patch redaction_event_member_notes_path(@event, @student), params: { show: "1" }
    delete destroy_user_session_path
    sign_in @admin
    get first
    assert_includes response.body, "Privileged note redacted"
    assert_not_includes response.body, "First protected text"
    sign_in @operator
    get first
    assert_response :success
    assert_not_includes response.body, "Privileged"
    assert_not_includes response.body, "First protected text"
    assert_not_includes response.body, "Show privileged notes"
    patch redaction_event_member_notes_path(@event, @student), params: { show: "1" }
    assert_response :forbidden
  end

  private
    def grant(key, recipient, coverage = "event")
      @event.event_permission_grants.create!(recipient: recipient, capability: key, coverage: coverage)
    end
end
