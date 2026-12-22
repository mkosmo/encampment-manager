require "test_helper"

class StaffDirectoryTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @director = Person.create!(local_name: "Director")
    @user = users(:one)
    @user.update!(person: @director)
    sign_in @user
    wing = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    @event = Event.create!(name: "Camp", organization: wing, activity_director: @director)
    @staff = Person.create!(capid: "12345")
    member = CAPWATCH::Member.create!(capid: @staff.capid, name_first: "Pat", name_last: "Smith", rank: "Maj")
    member.contacts.create!(record_type: "EMAIL", priority: "PRIMARY", contact: "pat@example.org")
    member.contacts.create!(record_type: "CELL PHONE", priority: "PRIMARY", contact: "5555551234")
    @event.staff_assignments.create!(person: @staff, title: "Lead", department: "Support")
    @path = event_reports_staff_directory_path(@event)
    @edit = event_reports_staff_directory_contact_path(@event, @staff)
  end

  test "one entry per person with primary contacts only" do
    @event.staff_assignments.create!(person: @staff, title: "Medic")
    CAPWATCH::MemberContact.create!(capid: @staff.capid, record_type: "EMAIL", priority: "PRIMARY",
      contact: "private@example.org", do_not_contact: true)
    get @path
    assert_response :success
    assert_select "tbody tr", count: 2
    assert_select "tbody th", text: /Maj Pat Smith/, count: 1
    assert_select "td", text: /Lead · Support.*Medic/m
    assert_select "a[href='mailto:pat@example.org']"
    assert_select "a[href='tel:5555551234']", text: "(555) 555-1234"
    assert_not_includes response.body, "private@example.org"
  end

  test "formats ten-digit overrides and preserves international numbers" do
    patch @edit, params: { staff_contact: { cell_phone: "555.555.9876" } }
    get @path
    assert_select "a[href='tel:5555559876']", text: "(555) 555-9876"
    get edit_event_reports_staff_directory_contact_path(@event, @staff)
    assert_select "nav[aria-label=Breadcrumb] a[href=?]", event_reports_path(@event), count: 1
    assert_select "input[type=tel][value='(555) 555-9876']"
    assert_includes response.body, "Default cell: (555) 555-1234"
    patch @edit, params: { staff_contact: { cell_phone: "+15555559876" } }
    get @path
    assert_select "a[href='tel:+15555559876']", text: "+15555559876"
  end

  test "director can override one field and restore the primary" do
    patch @edit, params: { staff_contact: { email: "camp@example.org" } }
    assert_response :redirect
    follow_redirect!
    assert_select "a[href='mailto:camp@example.org']"
    assert_select "a[href='tel:5555551234']"
    patch @edit, params: { staff_contact: { email: "" } }
    assert_empty @event.staff_contacts.reload
    get @path
    assert_select "a[href='mailto:pat@example.org']"
  end

  test "event viewers can read contacts but cannot change them" do
    viewer = Person.create!(local_name: "Viewer")
    viewer.role_assignments.create!(scope_type: "event", event: @event, role: "viewer")
    @user.update!(person: viewer)
    get event_reports_path(@event)
    assert_select "a[href=?]", @path
    assert_select "a[href=?]", event_reports_flight_rosters_path(@event), count: 0
    get @path
    assert_select "nav[aria-label=Breadcrumb] a[href=?]", event_reports_path(@event), count: 1
    assert_response :success
    assert_select "a[href='mailto:pat@example.org']"
    assert_select "a", text: "Edit contact", count: 0
    patch @edit, params: { staff_contact: { email: "bad@example.org" } }
    assert_response :forbidden
  end

  test "contact changes stay in the selected event and reject invalid numbers" do
    other = Event.create!(name: "Other", organization: @event.organization, activity_director: @director)
    other.staff_assignments.create!(person: @staff, title: "Lead")
    patch @edit, params: { staff_contact: { cell_phone: "not a number" } }
    assert_response :unprocessable_entity
    patch @edit, params: { staff_contact: { email: "other@example.org" } }
    assert_response :redirect
    get event_reports_staff_directory_path(other)
    assert_select "a[href='mailto:pat@example.org']"
    assert_not_includes response.body, "other@example.org"
  end

  test "profile defaults apply per field between event overrides and CAPWATCH" do
    @user.update!(person: @staff)
    login = @user.email
    get profile_path
    assert_response :success
    assert_includes response.body, "pat@example.org"
    patch profile_path, params: { profile_contact: { person_id: @director.id, email: "profile@example.org", cell_phone: "5555559876" } }
    assert_redirected_to profile_path
    assert_nil @director.reload.profile_contact
    assert_equal login, @user.reload.email
    get @path
    assert_select "a[href='mailto:profile@example.org']"
    assert_select "a[href='tel:5555559876']"
    patch @edit, params: { staff_contact: { cell_phone: "5555553333" } }
    get @path
    assert_select "a[href='mailto:profile@example.org']"
    assert_select "a[href='tel:5555553333']"
    patch profile_path, params: { profile_contact: { email: "", cell_phone: "" } }
    assert_nil @staff.reload.profile_contact
    get @path
    assert_select "a[href='mailto:pat@example.org']"
    assert_select "a[href='tel:5555553333']"
  end

  test "staff can edit themselves only" do
    @user.update!(person: @staff)
    get @path
    assert_response :success
    patch @edit, params: { staff_contact: { cell_phone: "555-555-1245" } }
    assert_response :redirect
    patch event_reports_staff_directory_contact_path(@event, @director), params: { staff_contact: { email: "bad@example.org" } }
    assert_response :forbidden
  end

  test "unrelated people cannot access the directory or be edited" do
    guest = Person.create!(local_name: "Guest")
    get edit_event_reports_staff_directory_contact_path(@event, guest)
    assert_response :not_found
    @user.update!(person: guest)
    sign_in @user
    get @path
    assert_response :forbidden
  end
end
