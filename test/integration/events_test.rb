require "test_helper"

class EventsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @wing = CAPWATCH::Organization.create!(orgid: "100", next_level: 100, name: "Example Wing")
    @unit = CAPWATCH::Organization.create!(orgid: "101", next_level: 100, name: "Example Squadron")
    @outside = CAPWATCH::Organization.create!(orgid: "102", next_level: 102, name: "Other Wing")
    @person = Person.create!(local_name: "Staff")
    users(:one).update!(person: @person, otp_required_for_login: true, otp_secret: User.generate_otp_secret)
    sign_in users(:one)
    @details = { activity_director_identifier: Person.create!(local_name: "Director").id,
      name: "Summer Encampment", orgid: @unit.orgid, start_date: "2027-06-10", end_date: "2027-06-17",
      description: "<div><strong>Bring your ID</strong></div><ul><li>Water bottle</li></ul>",
      registration_zone_url: "https://example.org/register?id=42" }
  end

  test "event breadcrumbs link parents and identify the current page" do
    event = Event.create!(@details)
    @person.role_assignments.create!(role: "admin", scope_type: "event", event: event)
    get event_path(event)
    assert_select "nav[aria-label=Breadcrumb]" do
      assert_select "a", count: 1
      assert_select "a[href=?]", events_path, text: "Events"
      assert_select "[aria-current=page]", text: event.name
    end

    get edit_event_path(event)
    assert_select "nav[aria-label=Breadcrumb]" do
      assert_select "a[href=?]", event_path(event), text: event.name
      assert_select "[aria-current=page]", text: "Edit event"
    end
  end

  test "event URLs follow renames, custom slugs and old links without changing identity" do
    event = Event.create!(@details)
    @person.role_assignments.create!(role: "admin", scope_type: "event", event: event)
    assert_equal "/events/summer-encampment", event_path(event)
    assert_equal "/events/summer-encampment/accountability", event_accountability_path(event)
    get edit_event_path(event)
    assert_select "input[name='event[custom_slug]']"
    patch event_path(event), params: { event: { name: "Winter Encampment 2027" } }
    assert_redirected_to "/events/winter-encampment-2027"
    patch event_path(event.reload), params: { event: { custom_slug: " TXWG Winter 2027 " } }
    assert_redirected_to "/events/txwg-winter-2027"
    event.reload
    event.update!(name: "New event name")
    assert_equal "txwg-winter-2027", event.to_param
    [ event.id, "summer-encampment", "winter-encampment-2027" ].each do |old_id|
      get event_path(old_id)
      assert_redirected_to event_path(event)
      get event_permissions_path(old_id)
      assert_response :success
    end
    patch event_path(event), params: { event: { custom_slug: "" } }
    assert_redirected_to "/events/new-event-name"
    assert_equal event.id, Event.friendly.find("txwg-winter-2027").id
    event.reload.update!(name: "Summer Encampment")
    assert_equal "summer-encampment", event.to_param
    assert_equal 4, event.slugs.count
  end

  test "duplicate names, reserved routes and old slugs cannot take over other events" do
    event = Event.create!(@details)
    event.update!(name: "Other")
    copy = Event.create!(@details)
    assert_equal "summer-encampment-2", copy.slug
    @person.role_assignments.create!(role: "admin", scope_type: "event", event: copy)
    get event_path("summer-encampment")
    assert_response :forbidden
    patch event_path(copy), params: { event: { custom_slug: "summer-encampment" } }
    assert_response :unprocessable_content
    assert_select "form[action=?]", event_path(copy)
    assert_equal "summer-encampment-2", copy.reload.slug
    refute copy.update(custom_slug: event.id)
    refute copy.update(custom_slug: "new")
    assert_equal "event-new", Event.create!(@details.merge(name: "New")).slug
    assert_equal "event", Event.create!(@details.merge(name: "!!!")).slug
  end

  test "create, display and edit an encampment with rich details" do
    @person.role_assignments.create!(scope_type: "organization", organization: @wing, role: "admin")
    post events_path, params: { event: @details }
    event = Event.find_by!(name: @details[:name])
    assert_redirected_to event_path(event)
    follow_redirect!
    assert_select "nav[aria-label='Event tools'] a" do |links|
      assert_equal [ "Accountability", "Command dashboard", "Student roster", "Reports", "Meals",
        "Logistics", "Housing", "Schedule", "Safety" ], links.map { |link| link.text.strip }
    end
    assert_select "time[datetime='2027-06-10']"
    assert_select "time[datetime='2027-06-17']"
    assert_select ".event-details strong", text: "Bring your ID"
    assert_select ".event-details li", text: "Water bottle"
    assert_select "a[href=?][target=_blank][rel~=noopener][rel~=noreferrer]", @details[:registration_zone_url], text: "Registration Zone"
    get edit_event_path(event)
    assert_select "trix-editor#event_details[input]"
    assert_select "input[name='event[description]'][value=?]", @details[:description]
    patch event_path(event), params: { event: { orgid: @wing.orgid, description: "<em>New details</em>" } }
    assert_redirected_to event_path(event)
    assert_equal @wing, event.reload.organization
    assert_equal "<em>New details</em>", event.description.body.to_html
    assert_equal users(:one).id, event.versions.last.whodunnit
    patch event_path(event), params: { event: { orgid: @outside.orgid } }
    assert_response :forbidden
    assert_equal @wing, event.reload.organization
  end

  test "description-only edits are attributed and reifiable with their parent" do
    event = Event.create!(@details)
    @person.role_assignments.create!(role: "admin", scope_type: "event", event: event)
    patch event_path(event), params: { event: { description: "<div>Revised</div>" } }
    assert_redirected_to event_path(event)

    text = event.reload.description
    assert_equal "Revised", text.to_plain_text
    version = text.versions.last
    assert_equal "update", version.event
    assert_equal users(:one).id, version.whodunnit
    assert_equal @details[:description], version.reify.body.to_html
    parent_version = event.versions.last
    assert_equal version.transaction_id, parent_version.transaction_id
    previous = parent_version.reify(has_one: true)
    assert_equal @details[:description], previous.description.body.to_html
    previous.save!
    assert_equal @details[:description], event.reload.description.body.to_html
    assert_equal 1, ActionText::RichText.where(record: event, name: "description").count
  end

  test "event admins can edit details without transferring ownership" do
    event = Event.create!(@details)
    @person.role_assignments.create!(role: "admin", scope_type: "event", event: event)
    get events_path
    assert_select "a[href=?]", new_event_path, count: 0
    get new_event_path
    assert_response :forbidden
    get edit_event_path(event)
    assert_response :success
    assert_select "select[name='event[orgid]']", count: 0
    patch event_path(event), params: { event: { name: "Updated" } }
    assert_equal "Updated", event.reload.name
    patch event_path(event), params: { event: { orgid: @outside.orgid } }
    assert_response :forbidden
    assert_equal @unit, event.reload.organization
  end

  test "viewers can read only their events and cannot edit" do
    event = Event.create!(@details)
    get event_path(event)
    assert_response :forbidden
    @person.role_assignments.create!(role: "viewer", scope_type: "event", event: event)
    get event_path(event)
    assert_response :success
    assert_select "a[href=?]", edit_event_path(event), count: 0
    patch event_path(event), params: { event: { description: "Changed" } }
    assert_response :forbidden
    assert_equal @details[:description], event.reload.description.body.to_html
  end

  test "invalid dates and unsafe links preserve the form and never save" do
    @person.role_assignments.create!(scope_type: "global", role: "admin")
    assert_no_difference "Event.count" do
      post events_path, params: { event: @details.merge(end_date: "2027-06-01", registration_zone_url: "javascript:alert(1)") }
    end
    assert_response :unprocessable_content
    assert_select "h1", text: "New event"
    assert_select "[role=alert] li", count: 2
    assert_select "input[name='event[name]'][value=?]", @details[:name]
    assert_select "option[selected][value=?]", @unit.orgid
    assert_not Event.new(@details.merge(start_date: nil)).valid?
    assert_not Event.new(@details.merge(end_date: nil)).valid?
    assert Event.new(@details.merge(end_date: @details[:start_date])).valid?
  end

  test "unsafe markup is stripped from saved descriptions" do
    html = '<div onclick="bad()"><a href="javascript:bad()">Link</a><img src="bad"><strong>Safe</strong></div>'
    event = Event.create!(@details.merge(description: html))
    assert_equal "<div><a>Link</a><strong>Safe</strong></div>", event.reload.description.body.to_html
  end
end
