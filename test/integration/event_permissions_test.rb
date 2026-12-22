require "test_helper"

class EventPermissionsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @director = Person.create!(local_name: "Director")
    @operator = Person.create!(local_name: "Operator")
    @admin = users(:one)
    @admin.update!(person: @director)
    @staff = users(:two)
    @staff.update!(person: @operator)
    unit = CAPWATCH::Organization.create!(orgid: "123", name: "Wing")
    @event = Event.create!(name: "Camp", organization: unit, activity_director: @director)
    @other = Event.create!(name: "Another", organization: unit, activity_director: @director)
    @squadron = @event.event_organizations.create!(name: "Training Squadron")
    @flight = @event.event_organizations.create!(parent: @squadron, name: "Alpha")
    @lead = @event.staff_assignments.create!(person: @director, department: "Training")
    @position = @event.staff_assignments.create!(person: @operator, manager: @lead, event_organization: @squadron)
    @cadet = Person.create!(local_name: "Example Cadet")
    @event.staff_assignments.create!(person: @cadet, event_organization: @flight)
    Accountability::Roster.new(@event).freeze!
    @attendee = @event.attendees.find_by!(person: @cadet)
    @outside = @event.attendees.find_by!(person: @director)
    @recipient = "person:#{@operator.id}"
    sign_in @admin
  end

  test "unit roster sorts no-shows below all other units" do
    @event.attendees.find_by!(person: @operator).update!(status: "absent")
    get event_my_unit_path(@event, unit: @squadron.id)
    assert_response :success
    assert_includes response.body, "1 member · 0 signed in on site · 1 no-show"
    rows = css_select("article[data-unit-roster-target=row]")
    assert_equal 2, rows.size
    assert_includes rows.first.text, "Example Cadet"
    assert_includes rows.last.text, "Operator"
    assert_includes rows.last.text, "No Show"
    get event_my_unit_path(@event, unit: @flight.id)
    assert_includes response.body, "1 member · 0 signed in on site · 0 no-shows"
  end

  test "unit view honors separate event-wide attendance grants" do
    @event.event_permission_grants.destroy_all
    @position.update!(access_approved: true, event_organization: nil)
    @event.update!(accountability_phase: "active")
    @attendee.update!(status: "present")
    grant("view_unit_rosters", @recipient)
    grant("confirm", @recipient)
    sign_in @staff
    path = event_my_unit_path(@event)
    data = { selected: [ "#{@attendee.id}:#{@attendee.lock_version}" ], location: "Gym" }
    post path, params: data
    assert_response :forbidden
    Accountability::Operations.new(@event, @admin).start_check!("Dinner")
    check = @event.attendance_checks.sole
    post path, params: data.merge(check_id: check.id)
    assert_equal "confirmed", check.entries.sole.status
    grant("relocate", @recipient)
    post path, params: data.merge(check_id: check.id, location: "Field", selected: [ "#{@attendee.id}:#{@attendee.reload.lock_version}" ])
    assert_equal "Field", @attendee.reload.location
  end

  test "view unit rosters expands visibility without giving attendance or notes outside assigned units" do
    @event.event_permission_grants.destroy_all
    @position.update!(access_approved: true)
    @event.update!(accountability_phase: "active")
    other = @event.event_organizations.create!(name: "Other Squadron")
    @lead.update!(event_organization: other)
    @outside.update!(status: "present")
    @attendee.update!(status: "present")
    grant("view_unit_rosters", @recipient)
    sign_in @staff
    path = event_my_unit_path(@event)
    get path, params: { unit: other.id }
    assert_response :success
    assert_includes response.body, "Director"
    assert_select "form#unit-attendance", count: 0
    assert_select "turbo-frame", count: 0
    get path
    assert_select "input[name=?]", "selected[]", count: 1
    post path, params: { selected: [ "#{@outside.id}:#{@outside.lock_version}" ], location: "Hall" }
    assert_response :forbidden
    assert_empty @outside.movements
    get event_accountability_path(@event)
    assert_response :forbidden
    @position.update!(event_organization: nil)
    get path
    assert_response :success
    assert_select "form#unit-attendance", count: 0
  end

  test "director can select any event unit without a unit assignment while staff stay in their branch" do
    other = @event.event_organizations.create!(name: "Second Squadron")
    @position.update!(access_approved: true)
    path = event_my_unit_path(@event)
    get event_path(@event)
    assert_select "nav[aria-label='Event tools'] a[href=?]", path, text: "My Flight / My Squadron"
    get path
    assert_select "select#unit option", text: "Second Squadron"
    assert_select "select#unit option", text: "Training Squadron › Alpha"
    get path, params: { unit: @squadron.id }
    assert_includes response.body, "Example Cadet"
    assert_includes response.body, "Operator"
    get path, params: { unit: @flight.id }
    assert_includes response.body, "Example Cadet"
    assert_not_includes response.body, "Operator"
    sign_in @staff
    get path
    assert_select "select#unit option", text: "Second Squadron", count: 0
    get path, params: { unit: other.id }
    assert_response :forbidden
  end

  test "unit attendance is automatic for approved positions and limited to their subtree" do
    @event.event_permission_grants.destroy_all
    @event.update!(accountability_phase: "active")
    @position.update!(access_approved: true)
    @attendee.update!(status: "present", location: "Private place")
    @outside.update!(status: "present")
    sign_in @staff
    path = event_my_unit_path(@event)
    get path
    assert_response :success
    assert_includes response.body, "Example Cadet"
    assert_not_includes response.body, "Private place"
    assert_select "input[name=?]", "selected[]", count: 1
    get path, params: { unit: @other.event_organizations.create!(name: "Other").id }
    assert_response :forbidden
    data = { selected: [ "#{@attendee.id}:#{@attendee.lock_version}" ], location: "Field" }
    post path, params: data.merge(selected: data[:selected] + [ "#{@outside.id}:#{@outside.lock_version}" ])
    assert_response :forbidden
    assert_empty @attendee.movements
    post path, params: data.merge(unit: @flight.id)
    assert_redirected_to event_my_unit_path(@event, unit: @flight.id)
    assert_equal "Field", @attendee.reload.location
    assert_equal @staff, @attendee.movements.sole.user
    assert_equal "attendance", @attendee.movements.sole.action
    post path, params: data
    assert_equal 1, @attendee.movements.count
    @position.update!(access_approved: false)
    get path
    assert_response :forbidden
    post path, params: data
    assert_response :forbidden
  end

  test "unit attendance only confirms the current check with matching permission" do
    @event.event_permission_grants.destroy_all
    @position.update!(access_approved: true)
    @event.update!(accountability_phase: "active")
    @attendee.update!(status: "present")
    Accountability::Operations.new(@event, @admin).start_check!("Dinner")
    check = @event.attendance_checks.sole
    sign_in @staff
    path = event_my_unit_path(@event)
    data = { selected: [ "#{@attendee.id}:#{@attendee.lock_version}" ], location: "Hall" }
    post path, params: data
    assert_empty @attendee.movements
    post path, params: data.merge(check_id: check.id)
    assert_equal "pending", check.entries.sole.status
    assert_equal 1, @attendee.movements.count
    grant("confirm", @recipient, "tree")
    post path, params: data.merge(check_id: check.id, selected: [ "#{@attendee.id}:#{@attendee.reload.lock_version}" ])
    assert_equal "confirmed", check.entries.sole.status
    assert_equal 2, @attendee.movements.count
  end

  test "pickup departments include inherited assignments and combine with a flight without duplicates" do
    @event.update!(accountability_phase: "active")
    @event.attendees.each { |a| a.update!(status: "present") }
    @cadet.update!(capid: "01234")
    path = event_location_scan_path(@event)
    filters = { location: "Bus", departments: [ @lead.event_department_id ] }
    get path, params: filters
    assert_response :success
    assert_select "input[type=hidden][name=?]", "departments[]", count: 1
    assert_includes response.body, "All on site (2)"
    post path, params: filters.merge(scan_code: "01234"), as: :json
    assert_response :unprocessable_entity
    get path, params: filters.merge(organization: @squadron.id)
    assert_includes response.body, "All on site (3)"
    @position.update!(department: "Operations")
    get path, params: filters
    assert_includes response.body, "All on site (1)"
    post path, params: filters.merge(scan_code: "01234", organization: @flight.id), as: :json
    assert_response :success
  end

  test "scanning respects grant coverage and the selected organization tree" do
    @position.update!(access_approved: true)
    @event.event_permission_grants.destroy_all
    @event.update!(accountability_phase: "active")
    @cadet.update!(capid: "01234")
    CAPWATCH::Member.create!(capid: "56789", orgid: "123", name_first: "Example", name_last: "Director")
    @director.update!(capid: "56789")
    @attendee.update!(status: "present")
    @outside.update!(status: "present")
    grant = @event.event_permission_grants.create!(recipient: @recipient, capability: "dashboard", coverage: "tree")
    sign_in @staff
    path = event_location_scan_path(@event)
    get path, params: { location: "Career fair" }
    assert_response :success
    assert_select "input[name=scan_code]", count: 0
    assert_includes response.body, "01234"
    assert_not_includes response.body, "56789"
    post path, params: { location: "Career fair", scan_code: "01234" }, as: :json
    assert_response :forbidden
    grant.update!(capability: "relocate")
    post path, params: { location: "Career fair", scan_code: "56789" }, as: :json
    assert_response :unprocessable_entity
    assert_empty @outside.movements
    post path, params: { location: "Career fair", scan_code: "01234", organization: @squadron.id }, as: :json
    assert_response :success
    assert_equal "Career fair", @attendee.reload.location
    assert_equal @staff, @attendee.movements.last.user
  end

  test "no-show permission works before opening, within the granted branch only" do
    @position.update!(access_approved: true)
    sign_in @staff
    path = move_event_attendee_path(@event, @attendee.id)
    post path, params: { movement: "no_show", revision: @attendee.lock_version }
    assert_response :forbidden
    grant("no_show", @recipient, "tree")
    get event_attendee_path(@event, @attendee)
    assert_select "input[name=movement][value=no_show]"
    post move_event_attendee_path(@event, @outside.id), params: { movement: "no_show", revision: @outside.lock_version }
    assert_response :forbidden
    post path, params: { movement: "no_show", revision: @attendee.lock_version }
    assert_equal "absent", @attendee.reload.status
    assert_equal @staff, @attendee.movements.sole.user
  end

  test "report sets use approved positions without implying operational permissions" do
    @position.update!(access_approved: true)
    @event.event_permission_grants.destroy_all
    set = @event.event_permission_sets.new
    set.configure!("Flight paperwork", %w[flight_rosters door_cards])
    @event.event_permission_grants.create!(recipient: @recipient, event_permission_set: set, coverage: "tree")
    permissions = access
    assert_equal Set[@squadron.id, @flight.id], permissions.report_units("flight_rosters")
    assert permissions.allows?("door_cards")
    %w[dormitory_rosters dashboard details housing].each { |key| refute permissions.allows?(key) }
    grant("door_cards", @recipient)
    assert_nil access.report_units("door_cards")
    assert_equal Set[@squadron.id, @flight.id], access.report_units("flight_rosters")
    @position.update!(access_approved: false)
    refute access.allows?("door_cards")
    refute access.allows?("flight_rosters")
  end

  test "group grants cross departments, preserve coverage and remain distinct from direct grants" do
    post save_group_event_permissions_path(@event), params: { name: " Senior Executive ", description: "Leadership" }
    group = @event.event_permission_groups.sole
    path = event_permissions_path(@event, tab: "groups", group_id: group.id)
    assert_redirected_to path
    assert_equal "Senior Executive", group.name
    assert_equal @admin.id, group.versions.sole.whodunnit
    get path
    assert_response :success
    assert_select "input[value=?]", @operator.id
    assert_select "option[value=override_sign_in]", count: 0
    patch change_members_event_permissions_path(@event), params: { group_id: group.id, people: [ @operator.id, @cadet.id ], operation: "add" }
    assert_redirected_to path
    assert_equal 2, group.memberships.count
    assert_equal @admin.id, group.memberships.first.versions.sole.whodunnit
    post event_permissions_path(@event), params: { group_id: group.id, permission: "sign_in", coverage: "tree" }
    assert_redirected_to path
    assert access.allows?("sign_in", @cadet.id)
    refute access.allows?("sign_in", @director.id)
    set = @event.event_permission_sets.find_by!(name: "Logistics Operator")
    post event_permissions_path(@event), params: { recipients: [ group.recipient ], permission: "set:#{set.id}", coverage: "event" }
    assert access.allows?("issue", @director.id)
    assert EventAccess.new(@event, @cadet).allows?("issue", @director.id)
    get event_permissions_path(@event, tab: "effective", person_id: @operator.id)
    assert_includes response.body, "Group · Senior Executive"
    get event_permissions_path(@event, tab: "groups")
    assert_select "a[href=?]", path, text: /2 members · 2 grants/
    post save_group_event_permissions_path(@event), params: { group_id: group.id, name: "Command" }
    assert_equal "Command", group.reload.name
    @event.event_permission_grants.create!(recipient: @recipient, coverage: "event", capability: "issue")
    patch change_members_event_permissions_path(@event), params: { group_id: group.id, people: [ @operator.id ], operation: "remove" }
    refute access.allows?("sign_in", @cadet.id)
    assert access.allows?("issue", @director.id)
    refute access.allows?("receive", @director.id)
    delete revoke_event_permissions_path(@event), params: { group_id: group.id, grant_ids: [ group.grants.find_by!(capability: "sign_in").id ] }
    assert_redirected_to path
    assert_equal 1, group.grants.count
    delete remove_group_event_permissions_path(@event), params: { group_id: group.id }
    assert_empty @event.event_permission_groups
    assert_empty group.grants
    refute EventAccess.new(@event, @cadet).allows?("issue", @director.id)
    assert access.allows?("issue", @director.id)
  end

  test "group membership and grants enforce event and individual boundaries" do
    group = @event.event_permission_groups.create!(name: "Executive")
    outsider = Person.create!(local_name: "Other staff")
    @other.staff_assignments.create!(person: outsider)
    @event.staff_assignments.create!(person: outsider, access_approved: false)
    data = { group_id: group.id, people: [ @operator.id, outsider.id ], operation: "add" }
    patch change_members_event_permissions_path(@event), params: data
    assert_empty group.memberships
    patch change_members_event_permissions_path(@other), params: data
    assert_response :not_found
    refute @other.event_permission_grants.new(recipient: group.recipient, capability: "sign_in", coverage: "event").valid?
    EventPermissionGrant::INDIVIDUAL_ONLY.each do |key|
      refute @event.event_permission_grants.new(recipient: group.recipient, capability: key, coverage: "event").valid?
    end
    sign_in @staff
    patch change_members_event_permissions_path(@event), params: data.merge(people: [ @operator.id ])
    assert_response :forbidden
    assert_empty group.memberships
    delete remove_group_event_permissions_path(@event), params: { group_id: group.id }
    assert_response :forbidden
    assert group.reload
  end

  test "group access follows approved staff positions and ends with the last position" do
    group = @event.event_permission_groups.create!(name: "Executive")
    group.memberships.create!(person: @operator)
    @event.event_permission_grants.create!(recipient: group.recipient, capability: "housing", coverage: "event")
    assert access.allows?("housing")
    @position.update!(access_approved: false)
    refute access.allows?("housing")
    second = @event.staff_assignments.create!(person: @operator)
    @position.destroy!
    assert access.allows?("housing")
    second.destroy!
    assert_empty group.memberships.reload
    refute access.allows?("housing")
  end

  test "person editor changes direct permissions and sets without copying inherited access" do
    set = @event.event_permission_sets.find_by!(name: "Logistics Operator")
    path = event_permissions_path(@event, tab: "person", person_id: @operator.id)
    get path
    assert_response :success
    assert_select "input[value='event:housing']"
    assert_select "input[value='unit:housing']", count: 0
    assert_select "input[value='event:confirm'][checked]", count: 0
    assert_select "details", text: /Accountability Scanner/
    data = { person_id: @operator.id, revision: css_select("input[name=revision]").first["value"],
      choices: [ "none", "tree:sign_in", "event:housing", "unit:set:#{set.id}" ] }
    patch save_person_event_permissions_path(@event), params: data
    assert_redirected_to path
    direct = @event.event_permission_grants.where(recipient: @recipient)
    assert_equal 3, direct.count
    assert_equal @admin.id, direct.find_by!(capability: "housing").versions.sole.whodunnit
    assert access.allows?("sign_in", @cadet.id)
    assert access.allows?("issue", @operator.id)
    patch save_person_event_permissions_path(@event), params: data.merge(choices: [ "none" ])
    assert_equal 3, direct.count
    get path
    data[:revision] = css_select("input[name=revision]").first["value"]
    patch save_person_event_permissions_path(@event), params: data.merge(choices: [ "none", "unit:housing" ])
    assert_equal 3, direct.count
    patch save_person_event_permissions_path(@event), params: data.merge(choices: [ "none" ])
    assert_empty direct.reload
    assert access.allows?("confirm", @cadet.id)
  end

  test "person editor rejects other events and unauthorized operators" do
    data = { person_id: @operator.id, revision: "invalid", choices: [ "none", "event:issue" ] }
    patch save_person_event_permissions_path(@other), params: data
    assert_response :not_found
    sign_in @staff
    patch save_person_event_permissions_path(@event), params: data
    assert_response :forbidden
  end

  test "director assigns, inspects, edits and revokes grants with attribution" do
    get event_permissions_path(@event)
    assert_response :success
    assert_select "summary", text: "Assign permissions"
    picker_ids = css_select("input[role=combobox]").map { |input| input["id"] }
    assert_equal picker_ids.uniq, picker_ids
    assert_equal EventPermissionGrant::CAPABILITIES.keys.sort, EventPermissionGrant::SECTIONS.values.flatten.sort
    assert_select "input[value=?]", @recipient
    assert_difference "EventPermissionGrant.count", 2 do
      post event_permissions_path(@event), params: { recipients: [ @recipient, "cadre" ], permission: "sign_in", coverage: "tree" }
    end
    grants = @event.event_permission_grants.where(capability: "sign_in")
    grant = grants.find_by!(recipient: @recipient)
    assert_equal @admin.id, grant.versions.first.whodunnit
    get event_permissions_path(@event), params: { tab: "effective", person_id: @operator.id }
    assert_response :success
    assert_select "dd", text: /Alpha.*Operator/
    patch event_permission_path(@event, grant), params: { permission: "print", coverage: "event" }
    assert_equal "print", grant.reload.capability
    assert_difference "EventPermissionGrant.count", -2 do
      delete revoke_event_permissions_path(@event), params: { grant_ids: [ grant.id, *grants.ids ].uniq }
    end
    assert_not access.allows?("print")
  end

  test "sets can be edited and copied, assigned sets cannot be deleted and grants cannot cross events" do
    post save_set_event_permissions_path(@event), params: { name: "Checkout", capabilities: %w[sign_out leave] }
    set = @event.event_permission_sets.find_by!(name: "Checkout")
    get event_permissions_path(@event), params: { tab: "sets" }
    assert_response :success
    post event_permissions_path(@event), params: { recipients: [ @recipient ], permission: "set:#{set.id}", coverage: "unit" }
    assert access.allows?("sign_out", @operator.id)
    assert_not access.allows?("sign_out", @cadet.id)
    post save_set_event_permissions_path(@event), params: { set_id: set.id, name: set.name, capabilities: %w[print] }
    assert_not access.allows?("sign_out")
    assert access.allows?("print")
    delete remove_set_event_permissions_path(@event), params: { set_id: set.id }
    assert EventPermissionSet.exists?(set.id)
    post copy_set_event_permissions_path(@other), params: { name: "Copy", source_id: set.id }
    copy = @other.event_permission_sets.find_by!(name: "Copy")
    assert_equal %w[print], copy.capabilities
    assert_empty copy.grants
    assert_no_difference "EventPermissionGrant.count" do
      post event_permissions_path(@other), params: { recipients: [ "staff", @recipient ], permission: "leave", coverage: "event" }
      post event_permissions_path(@other), params: { recipients: [ "staff" ], permission: "set:#{set.id}", coverage: "event" }
      assert_response :not_found
    end
  end

  test "default staff can scan but cannot sign in, print, export, issue equipment or administer" do
    sign_in @staff
    get event_permissions_path(@event)
    assert_response :forbidden
    post event_permissions_path(@event), params: { recipients: [ @recipient ], permission: "print", coverage: "event" }
    assert_response :forbidden
    get event_accountability_path(@event)
    assert_response :success
    assert_select "a", text: "Download CSV", count: 0
    get report_event_accountability_path(@event)
    assert_response :forbidden
    get event_attendee_path(@event, @attendee)
    assert_response :success
    assert_select "a", text: "Print Luggage Tags", count: 0
    get label_event_attendee_path(@event, @attendee, kind: "luggage")
    assert_response :forbidden
    post move_event_attendee_path(@event, @attendee), params: { movement: "sign_in" }
    assert_response :forbidden
    post issue_event_logistics_path(@event), params: { person_id: @cadet.id }
    assert_response :forbidden
    assert access.allows?("confirm")
    assert access.allows?("relocate")
  end

  test "department inheritance changes access immediately and branch grants follow the reporting line" do
    @lead.update!(department: "administration")
    assert access.allows?("sign_in")
    assert access.allows?("print")
    @position.update!(department: "Logistics")
    assert_not access.allows?("sign_in")
    assert access.allows?("issue")
    grant("leave", "branch:#{@lead.id}")
    assert access.allows?("leave")
    @position.update!(manager: nil)
    assert_not access.allows?("leave")
    grant("return", @recipient)
    @position.destroy!
    assert_not access.allows?("return")
    assert_not access.allows?("dashboard")
  end

  test "scoped grants filter dashboard, CSV, detail pages and individual actions by matching positions" do
    @event.event_permission_grants.destroy_all
    %w[print export].each { |key| grant(key, "organization:#{@squadron.id}", "tree") }
    other_unit = @event.event_organizations.create!(name: "Other")
    @event.staff_assignments.create!(person: @operator, event_organization: other_unit)
    @lead.update!(event_organization: other_unit)
    sign_in @staff
    assert access.allows?("dashboard")
    assert_equal [ @operator.id, @cadet.id ].sort, access.person_ids("dashboard").sort
    get live_event_accountability_path(@event)
    assert_response :success
    assert_select "li[data-attendee]", count: 2
    assert_not_includes response.body, "Director"
    get report_event_accountability_path(@event)
    assert_includes response.body, "Example Cadet"
    assert_not_includes response.body, "Director"
    get event_attendee_path(@event, @outside, details: 1)
    assert_response :forbidden
    get label_event_attendee_path(@event, @outside, kind: "luggage")
    assert_response :forbidden
    get label_event_attendee_path(@event, @attendee, kind: "luggage")
    assert_response :success
    grant("equipment", @recipient, "unit")
    get event_logistics_path(@event), params: { person_id: @cadet.id }
    assert_response :forbidden
    post issue_event_logistics_path(@event), params: { person_id: @operator.id }
    assert_response :forbidden
  end

  test "managers cannot change access through a department or newly added position" do
    report = @event.staff_assignments.create!(person: @cadet, manager: @position)
    sign_in @staff
    patch event_staff_assignment_path(@event, report), params: { staff_assignment: { department: "Administration" } }
    assert_response :forbidden
    post event_staff_assignments_path(@event), params: { staff_assignment: { manager_id: @position.id, identifier: @operator.id } }
    pending = @event.staff_assignments.find_by!(access_approved: false)
    grant("sign_out", "branch:#{pending.id}")
    assert_not access.allows?("sign_out")
    patch approve_event_permissions_path(@event), params: { positions: [ pending.id ] }
    assert_response :forbidden
    sign_in @admin
    patch approve_event_permissions_path(@event), params: { positions: [ pending.id ] }
    assert access.allows?("sign_out")
  end

  test "CAPWATCH membership types and individual grants add together only for this event" do
    @operator.update!(capid: "770001")
    member = CAPWATCH::Member.create!(capid: "770001", record_type: "CADET")
    @staff.reload
    grant("print", "cadre")
    grant("sign_out", "senior")
    grant("leave", @recipient)
    assert access.allows?("print")
    assert access.allows?("leave")
    assert_not access.allows?("sign_out")
    member.update!(record_type: "SENIOR")
    @staff.reload
    assert access.allows?("sign_out")
    assert_not access.allows?("print")
    @other.staff_assignments.create!(person: @operator)
    assert_not EventPolicy.new(@staff, @other).operations.allows?("leave")
    member.destroy!
    @staff.reload
    assert_not access.allows?("dashboard")
  end

  test "window management cannot be used to bulk mark no-shows without permission" do
    sign_in @staff
    grant("windows", "staff")
    post start_event_accountability_path(@event)
    assert @event.reload.in_processing?
    post finish_event_accountability_path(@event), params: { no_show_ids: [ @attendee.id ], review_revision: @event.arrival_revision }
    assert_response :forbidden
    assert_equal "expected", @attendee.reload.status
    assert @event.reload.in_processing?
    post transition_event_accountability_path(@event), params: { from: "active", to: "closed" }
    assert_response :forbidden
  end

  test "event-wide logistics excludes unrelated people from search, details, issues and returns" do
    outsider = Person.create!(local_name: "Outside Driver", capid: "08912")
    @other.staff_assignments.create!(person: outsider)
    old_issue = @event.equipment_issues.create!(person: outsider, user: @admin, item: "Other van", quantity: 1, returnable: true)
    %w[issue receive].each { |key| grant(key, @recipient) }
    sign_in @staff

    %w[equipment issue receive].each do |key|
      assert_not access.allows?(key, outsider.id)
      assert access.allows?(key, @cadet.id)
    end
    [ "Outside", outsider.capid, outsider.id ].each do |term|
      get event_logistics_path(@event), params: { person_search: term }
      assert_response :success
      assert_includes response.body, "No matching people."
      assert_not_includes response.body, "Outside Driver"
      assert_not_includes response.body, "Other van"
    end
    get event_logistics_path(@event), params: { person_id: outsider.id }
    assert_response :forbidden
    assert_no_difference "EquipmentIssue.count" do
      post issue_event_logistics_path(@event), params: {
        person_id: outsider.id, equipment_issue: { item: "Radio", quantity: 1 }
      }
      assert_response :forbidden
    end
    post receive_event_logistics_path(@event), params: { person_id: outsider.id, issue_id: old_issue.id }
    assert_response :forbidden
    assert old_issue.reload.outstanding?
  end

  test "full logistics directory is an individual event grant and preserves separate write scopes" do
    outsider = Person.create!(local_name: "External Driver")
    %w[staff cadre].each do |recipient|
      assert_not @event.event_permission_grants.new(recipient: recipient, capability: "equipment_directory", coverage: "event").valid?
    end
    assert_raises(ActiveRecord::RecordInvalid) { grant("equipment_directory", @recipient, "tree") }
    assert_raises(ActiveRecord::RecordInvalid) do
      @event.event_permission_sets.new.configure!("Invalid", %w[equipment_directory])
    end
    post event_permissions_path(@event), params: {
      recipients: [ @recipient ], permission: "equipment_directory", coverage: "event"
    }
    assert_redirected_to event_permissions_path(@event)
    sign_in @staff
    get event_logistics_path(@event), params: { person_search: "External Driver" }
    assert_includes response.body, "External Driver"
    grant("issue", @recipient, "unit")
    params = { person_id: outsider.id, equipment_issue: { item: "Van", quantity: 1, returnable: "1" } }
    post issue_event_logistics_path(@event), params: params
    assert_response :forbidden
    grant("issue", @recipient)
    assert_difference "EquipmentIssue.count" do
      post issue_event_logistics_path(@event), params: params
    end
    post receive_event_logistics_path(@event), params: { person_id: outsider.id, issue_id: @event.equipment_issues.sole.id }
    assert_response :forbidden
    @other.staff_assignments.create!(person: @operator)
    @other.event_permission_grants.create!(recipient: @recipient, capability: "equipment", coverage: "event")
    get event_logistics_path(@other), params: { person_id: outsider.id }
    assert_response :forbidden
    @event.event_permission_grants.find_by!(capability: "equipment_directory").destroy!
    get event_logistics_path(@event), params: { person_id: outsider.id }
    assert_response :forbidden
  end

  private
    def access
      EventPolicy.new(@staff, @event).operations
    end

    def grant(key, recipient, coverage = "event")
      @event.event_permission_grants.create!(recipient: recipient, capability: key, coverage: coverage)
    end
end
