require "test_helper"

class RoomKeysTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @director = Person.create!(local_name: "Director")
    @user = users(:one)
    @user.update!(person: @director)
    sign_in @user
    unit = CAPWATCH::Organization.create!(orgid: "115", name: "Example Wing")
    @event = Event.create!(name: "Test Camp", activity_director: @director, organization: unit)
    @staff = Person.create!(local_name: "Key Holder")
    @event.staff_assignments.create!(person: @staff)
    @a, @b = %w[691 681].map { |name| @event.dorm_buildings.create!(name: name).dorm_rooms.create!(name: "1-101") }
    @path = event_room_keys_path(@event)
    @outside = Person.create!(local_name: "Other Driver")
    save_counts({ @a.id => 2, @b.id => 1 })
    @one, @two = @a.room_keys.order(:number).to_a
    @three = @b.room_keys.sole
  end

  test "holder lookup shows available room copies and all outstanding loans for the holder" do
    @a.dorm_beds.create!(event: @event, number: 1, person: @staff)
    issue([ @one, @three ])
    get holder_event_room_keys_path(@event), params: { person_id: @staff.id }
    assert_response :success
    assert_equal "691/1-101", response.parsed_body["room"]
    assert_equal [ @two.id ], response.parsed_body["available"].pluck("id")
    assert_equal [ { "label" => @one.label, "holder" => "Key Holder" } ], response.parsed_body["issued"]
    assert_equal [ @three.label, @one.label ], response.parsed_body["held"]

    check_in([ @one.current_loan ])
    issue([ @one ], @director)
    get holder_event_room_keys_path(@event), params: { person_id: @staff.id }
    assert_equal [ @two.id ], response.parsed_body["available"].pluck("id")
    assert_equal [ { "label" => @one.label, "holder" => "Director" } ], response.parsed_body["issued"]
    assert_equal [ @three.label ], response.parsed_body["held"]

    get holder_event_room_keys_path(@event), params: { person_id: @outside.id }
    assert_response :not_found
  end

  test "inventory is idempotent, tags are unique and a bad count rolls back the batch" do
    save_counts({ @a.id => 2, @b.id => 1 }, { @one.id => "A-1" })
    assert_equal "691/1-101 #1 · A-1", @one.reload.label
    assert_equal 3, @event.room_keys.count
    save_counts({ @a.id => 3, @b.id => -1 })
    assert_equal 3, @event.room_keys.count
    save_counts({ @a.id => 3 }, { @two.id => "a-1" })
    assert_nil @two.reload.tag
    assert_equal 3, @event.room_keys.count
    assert @one.versions.exists?
    save_counts({ @a.id => 1 })
    assert_equal [ @one.id ], @a.room_keys.ids
  end

  test "bulk issue, partial return and stale check-in preserve the right checkout" do
    issue([ @one, @three ])
    assert_equal 2, @event.room_key_loans.count
    first = @one.current_loan
    assert_equal @staff, first.person
    assert_equal @user, first.user
    assert_equal @user.id, first.versions.last.whodunnit
    get @path, params: { tab: "returns" }
    assert_select "input[name='selected[]']", count: 2
    assert_includes response.body, "Key Holder"
    issue([ @two, @one ])
    assert_nil @two.reload.current_loan
    check_in([ first ])
    assert_equal @user, first.reload.returned_by
    issue([ @one ])
    current = @one.reload.current_loan
    check_in([ first, @three.current_loan ])
    assert_nil current.reload.returned_at
    assert_nil @three.current_loan.reload.returned_at
    check_in([ current, @three.current_loan ])
    assert_empty @event.room_key_loans.where(returned_at: nil)
    save_counts({ @b.id => 0 })
    assert @b.room_keys.exists?
    get @path, params: { tab: "history" }
    assert_response :success
    assert_select "li", text: /Key Holder.*Returned/m, count: 3
  end

  test "full directory finds CAPWATCH members and creates a person only at checkout" do
    CAPWATCH::Member.create!(capid: "603110", name_first: "Outside", name_last: "Driver", rank: "Capt")
    get @path, params: { person_search: "603110" }, as: :json
    assert_response :not_found
    sign_in @user
    selection = { person_id: "capid:603110", selected: [ @one.id ] }
    assert_no_difference "Person.count" do
      get @path, params: { tab: "issue", person_search: "603110" }
      assert_not_includes response.body, "603110"
      post issue_event_room_keys_path(@event), params: selection
      assert_response :not_found
      sign_in @user
      @event.event_permission_grants.create!(recipient: "person:#{@director.id}", capability: "equipment_directory", coverage: "event")
      get holder_event_room_keys_path(@event), params: { person_id: selection[:person_id] }
      assert_equal({ "room" => nil, "available" => [], "issued" => [], "held" => [] }, response.parsed_body)
      [ "603110", "Outside Dri" ].each do |query|
        get @path, params: { tab: "issue", person_search: query }
        assert_select "option[value='capid:603110']", text: /Capt Outside Driver/
      end
    end

    assert_difference "Person.count", 1 do
      post issue_event_room_keys_path(@event), params: selection
    end
    person = @one.reload.current_loan.person
    assert_equal "603110", person.capid
    assert_nil person.user
    get @path, params: { tab: "issue", person_search: "603110" }
    assert_select "option", text: /603110/, count: 1
    assert_select "option[value='#{person.id}']", text: /603110/
  end

  test "directory requires explicit access and a former participant's keys can still be recovered" do
    post issue_event_room_keys_path(@event), params: { person_id: @outside.id, selected: [ @one.id ] }
    assert_response :not_found
    sign_in @user
    get @path, params: { tab: "issue", person_search: "Driver" }
    assert_not_includes response.body, "Other Driver"
    grant = @event.event_permission_grants.create!(recipient: "person:#{@director.id}", capability: "equipment_directory", coverage: "event")
    get @path, params: { tab: "issue", person_search: "Driver" }
    assert_includes response.body, "Other Driver"
    issue([ @one ], @outside)
    assert_equal @outside, @one.current_loan.person
    grant.destroy!
    check_in([ @one.current_loan ])
    assert @one.current_loan.reload.returned_at
  end

  test "history combines room, key and holder filters across returns and outstanding loans" do
    @one.update!(tag: "Red-10")
    @staff.update!(capid: "123456")
    issue([ @one, @two, @three ])
    check_in([ @one.current_loan ])
    issue([ @one ], @director)

    get @path, params: { tab: "history", room: "691/1-101" }
    assert_select "ul.divide-y li", count: 3
    get @path, params: { tab: "history", key: "red-10" }
    assert_select "ul.divide-y li", count: 2
    get @path, params: { tab: "history", holder: "holder" }
    assert_select "ul.divide-y li", count: 3
    get @path, params: { tab: "history", room: "691", key: "#1", holder: "123456" }
    assert_select "ul.divide-y li", count: 1, text: /Returned/
    assert_select "input[name=key][value='#1']"
    get @path, params: { tab: "history", room: "681", key: "Red-10" }
    assert_includes response.body, "No checkouts match"
  end

  test "history keeps filters when paging" do
    51.times do
      @one.loans.create!(event: @event, person: @staff, user: @user, returned_by: @user, returned_at: Time.current)
    end
    issue([ @three ])
    get @path, params: { tab: "history", room: "691", key: "#1", holder: "Key Holder" }
    assert_select "ul.divide-y li", count: 50
    get css_select("nav[aria-label='Checkout history pages'] a").first["href"]
    assert_select "ul.divide-y li", count: 1
    assert_select "input[name=key][value='#1']"
    assert_select "input[name=room][value='691']"
    assert_select "input[name=holder][value='Key Holder']"
  end

  test "another event's keys cannot enter a batch even for a shared director" do
    other = Event.create!(name: "Second", activity_director: @director, organization: @event.organization)
    room = other.dorm_buildings.create!(name: "North").dorm_rooms.create!(name: "1")
    foreign = room.room_keys.create!(event: other, number: 1)
    post issue_event_room_keys_path(@event), params: { person_id: @staff.id, selected: [ @one.id, foreign.id ] }
    assert_response :not_found
    assert_nil @one.reload.current_loan
    assert_nil foreign.reload.current_loan
  end

  test "housing permission and privileged rooms are checked on every batch" do
    issue([ @one ])
    @a.dorm_beds.create!(event: @event, number: 1, person: @staff)
    @a.update!(privileged: true)
    @event.update!(activity_director: @staff)
    @event.staff_assignments.create!(person: @director, access_approved: true)
    get @path
    assert_response :forbidden
    @event.event_permission_grants.create!(recipient: "person:#{@director.id}", capability: "housing", coverage: "event")
    get holder_event_room_keys_path(@event), params: { person_id: @staff.id }
    assert_equal({ "room" => nil, "available" => [], "issued" => [], "held" => [] }, response.parsed_body)
    %w[inventory issue returns history].each do |tab|
      get @path, params: { tab: tab }
      assert_response :success
      assert_not_includes response.body, "691/1-101"
    end
    post issue_event_room_keys_path(@event), params: { person_id: @staff.id, selected: [ @three.id, @two.id ] }
    assert_response :not_found
    assert_nil @three.reload.current_loan
    sign_in @user
    patch check_in_event_room_keys_path(@event), params: { selected: [ @one.current_loan.id ] }
    assert_response :not_found
    sign_in @user
    get @path, params: { tab: "inventory" }
    patch inventory_event_room_keys_path(@event), params: { counts: { @a.id => 5 }, revision: css_select("#revision").first["value"] }
    assert_response :not_found
    assert_equal 2, @a.room_keys.count
  end

  private
    def save_counts(counts, tags = {})
      get @path, params: { tab: "inventory" }
      assert_response :success
      patch inventory_event_room_keys_path(@event), params: { counts: counts, tags: tags, revision: css_select("#revision").first["value"] }
      assert_response :see_other
    end

    def issue(keys, person = @staff)
      post issue_event_room_keys_path(@event), params: { selected: keys.map(&:id), person_id: person.id }
      assert_response :see_other
    end

    def check_in(loans)
      patch check_in_event_room_keys_path(@event), params: { selected: loans.map(&:id) }
      assert_response :see_other
    end
end
