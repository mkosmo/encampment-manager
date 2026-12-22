require "test_helper"

class ShirtReportsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @director = Person.create!(local_name: "Director")
    user = users(:one)
    user.update!(person: @director)
    sign_in user
    wing = CAPWATCH::Organization.create!(orgid: "101", name: "Wing")
    @event = Event.create!(name: "Camp", organization: wing, activity_director: @director)
    @flight = @event.event_organizations.create!(name: "Alpha", student_assignable: true)
    @student = @event.students.create!(person: Person.create!(capid: "012345"), registration_id: "1",
      registration_status: "Slotted", slotted: true, first_name: "Alex", last_name: "Example", grade: "C/Amn",
      event_organization: @flight, registration_data: "{}", registration_digest: "sample", shirt_size: "M", shirt_size_override: "XS")
    @staff = Person.create!(local_name: "Sam Jones", local_rank: "Capt")
    @event.staff_assignments.create!(person: @staff, title: "Mentor")
    @event.staff_assignments.create!(person: @staff, title: "Assistant")
    @event.staff_shirt_sizes.create!(person: @staff, size: "L")
    @event.staff_shirt_sizes.create!(person: @director, size: "XL")
    @order = event_reports_shirt_order_path(@event)
    @distribution = event_reports_shirt_distribution_path(@event)
    @plan = event_apparel_plan_path(@event)
  end

  test "the apparel plan is managed from the event and absent from both reports" do
    get event_path(@event)
    assert_select "nav[aria-label='Event actions'] a[href=?]", edit_event_apparel_plan_path(@event), text: "Apparel plan"
    [ @order, @distribution ].each do |path|
      get path
      assert_response :success
      assert_select "a[href=?]", edit_event_apparel_plan_path(@event), count: 0
    end
  end

  test "apparel preset combines students and explicitly assigned flight staff only once" do
    get edit_event_apparel_plan_path(@event), params: { preset: "flight" }
    assert_response :success
    assert_select "input[value='Hoodie']"
    patch @plan, params: { plan: preset }
    assert_redirected_to event_path(@event)
    get @order
    assert_response :success
    assert_select "h2", text: /9 items/
    get @order, params: { download: "1" }
    assert_response :success
    assert_not_includes response.body, "Jones"
    assert_includes response.body, "Coyote T-shirt,0,0,0,1,2,0,0,0,3"
    assert_includes response.body, "Flight T-shirt · Blue,2,0,0,1,0,0,0,0,3"
    assert_includes response.body, "Hoodie,1,0,0,1,1,0,0,0,3"
    get @distribution
    assert_select ".shirt-sheet", count: 2
    assert_select "tbody tr", count: 3
    assert_select "tbody tr", text: /Alex Example.*2 × Flight T-shirt · Blue.*1 × Hoodie/m
    assert_select "tbody tr", text: /Alex Example.*Coyote/m, count: 0
    assert_select "tbody tr", text: /Capt Sam Jones.*1 × Flight T-shirt · Blue/m
    assert_select "tbody tr", text: /Director.*2 × Coyote T-shirt/m
    get @distribution, params: { layout_order: "alphabetical" }
    assert_select ".shirt-sheet", count: 1
    assert_select "tfoot .disclosure"
  end

  test "unresolved sizes and colors do not produce order quantities" do
    @student.update!(shirt_size_override: nil)
    @event.update!(shirt_sizes_locked_at: Time.current)
    patch @plan, params: { plan: preset.except(:colors) }
    get @order
    assert_select ".shirt-sheet", text: /1 missing a size · 2 missing a flight color/
    assert_select "h2", text: /5 items/
    @student.update!(slotted: false, event_organization: nil)
    get @distribution
    assert_not_includes response.body, "Alex Example"
  end

  test "report grants are independent, scoped and cannot change the plan" do
    @event.update!(activity_director: @staff)
    @event.staff_assignments.create!(person: @director, event_organization: @flight, access_approved: true)
    grant = @event.event_permission_grants.create!(recipient: "person:#{@director.id}", capability: "shirt_order", coverage: "unit")
    get @order, params: { download: "1" }
    assert_includes response.body, "T-shirt,1,0,0,0,1,0,0,0,2"
    get @distribution
    assert_response :forbidden
    get event_path(@event)
    assert_response :success
    assert_select "a[href=?]", edit_event_apparel_plan_path(@event), count: 0
    get edit_event_apparel_plan_path(@event)
    assert_response :forbidden
    grant.update!(capability: "shirt_distribution")
    get @distribution
    assert_includes response.body, "Alex Example"
    assert_not_includes response.body, "Sam Jones"
    patch @plan, params: { plan: preset }
    assert_response :forbidden
  end

  test "quantities can vary per item and group without changing the roster" do
    plan = preset.deep_dup
    plan[:items]["1"]["students"] = "4"
    plan[:items]["2"]["staff"] = "0"
    patch @plan, params: { plan: plan }
    assert_redirected_to event_path(@event)
    get @order, params: { download: "1" }
    assert_includes response.body, "Flight T-shirt · Blue,4,0,0,1,0,0,0,0,5"
    assert_includes response.body, "Hoodie,1,0,0,1,0,0,0,0,2"
    assert_nil @event.staff_assignments.first.event_organization_id

    plan[:items]["1"]["students"] = "-1"
    patch @plan, params: { plan: plan }
    assert_response :unprocessable_content
    assert_equal 4, @event.reload.apparel_plan["items"][1]["students"]
  end

  test "skipping the flight shirts keeps the hoodie and survives a plan rename" do
    patch @plan, params: { plan: preset }
    items = @event.reload.apparel_plan["items"].deep_dup
    path = event_apparel_exclusion_path(@event, @student.person_id)
    patch path, params: { items: { items[1]["key"] => "none", items[2]["key"] => "standard" } }
    assert_response :see_other
    items[1]["name"] = "Skittles"
    patch @plan, params: { plan: preset.merge(items: items.each_with_index.to_h { |item, i| [ i.to_s, item ] }) }
    get @order, params: { download: "1" }
    assert_includes response.body, "Skittles · Blue,0,0,0,1,0,0,0,0,1"
    assert_includes response.body, "Hoodie,1,0,0,1,1,0,0,0,3"
    get @distribution
    assert_select "tbody tr", text: /Alex Example.*1 × Hoodie/m
    assert_select "tbody tr", text: /Alex Example.*Skittles/m, count: 0
    patch path, params: { items: { items[0]["key"] => "none" } }
    assert_response :unprocessable_content
    @event.lock_shirt_sizes!
    @event.update!(activity_director: @staff)
    users(:one).update!(otp_secret: User.generate_otp_secret, otp_required_for_login: true)
    @director.role_assignments.create!(scope_type: "global", role: "admin")
    patch path, params: { items: { items[1]["key"] => "standard", items[2]["key"] => "standard" } }
    assert_response :forbidden
    assert_equal items[1]["key"], @event.apparel_exclusions.sole.item_key
  end

  private
    def preset
      { items: ApparelPlan::FLIGHT_KIT.each_with_index.to_h { |item, i| [ i.to_s, item ] },
        assignments: { @staff.id => @flight.id }, colors: { @flight.id => "Blue" } }
    end
end
