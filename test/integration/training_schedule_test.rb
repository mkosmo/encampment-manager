require "test_helper"

class TrainingScheduleTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @director = Person.create!(local_name: "Director")
    @user = users(:one)
    @user.update!(person: @director)
    sign_in @user
    unit = CAPWATCH::Organization.create!(orgid: "201", name: "Unit")
    @event = Event.create!(name: "Camp", organization: unit, activity_director: @director,
      start_date: Date.new(2026, 12, 27), end_date: Date.new(2026, 12, 28))
    @path = event_training_schedule_path(@event)
    @edition = TrainingEdition.baseline
    @fields = { code: "L3", date: "2026-12-27", start_time: "08:00", end_time: "09:00", title: "Team talk" }
  end

  test "event viewers can open only the published calendar with no editor payload" do
    @event.update!(training_edition: @edition, training_mode: "all")
    post event_training_sessions_path(@event), params: { training_session: @fields }
    post publish_event_training_schedule_path(@event), params: { revision: TrainingReview.new(@event.reload).revision, acknowledge: "1" }
    @event.training_sessions.find_by!(published: false).update!(title: "Private change", location: "Private room")
    viewer = Person.create!(local_name: "Viewer")
    viewer.role_assignments.create!(role: "viewer", scope_type: "event", event: @event)
    @user.update!(person: viewer)

    get @path
    assert_select "a", text: "Calendar"
    get @path, params: { view: "calendar" }
    assert_response :success
    assert_select ".planner-published", count: 1
    assert_select ".planner form, .planner aside, [data-training-calendar-url-value]", count: 0
    data = JSON.parse(css_select(".planner").first["data-training-calendar-snapshot-value"])
    assert_equal [ "sessions" ], data.keys
    row = data.fetch("sessions").sole
    assert_equal "Team talk", row["title"]
    assert_equal 60, row["contact"]
    assert_not row.key?("lock_version")
    assert_not_includes response.body, "Private change"
    assert_not_includes response.body, "Private room"
    get @path, params: { draft: 1, view: "calendar" }
    assert_response :forbidden
    @event.reload.update!(training_published_at: nil)
    get @path, params: { view: "calendar" }
    assert_select ".planner", count: 0
    assert_not_includes response.body, "Team talk"
  end

  test "revert respects the selected organization, local start day and duplicate counts" do
    @event.update!(training_edition: @edition, training_mode: "organization")
    alpha, bravo = %w[Alpha Bravo].map { |name| @event.event_organizations.create!(name: name, student_assignable: true) }
    [ nil, bravo, alpha, alpha ].each do |unit|
      post event_training_sessions_path(@event), params: { training_session: @fields.merge(event_organization_id: unit&.id,
        codes: %w[L8A L8D], credit_minutes: 45, start_time: "23:30", end_time: "00:30", instructor: "Lead") }
    end
    post publish_event_training_schedule_path(@event), params: { revision: TrainingReview.new(@event.reload).revision, acknowledge: "1" }
    @event.reload
    drafts = @event.training_sessions.where(published: false)
    published = @event.training_sessions.where(published: true)
    original = published.order(:id).map(&:attributes)
    preserved, changed = drafts.where(event_organization: alpha).to_a
    changed.update!(title: "Changed")
    drafts.where.not(id: [ preserved.id, changed.id ]).each { |row| row.update!(title: "Leave alone") }
    post event_training_sessions_path(@event), params: { training_session: @fields.merge(event_organization_id: alpha.id,
      date: "2026-12-28", start_time: "00:00", end_time: "01:00", title: "Tomorrow") }
    path = revert_event_training_schedule_path(@event)
    Time.use_zone(@event.meal_time_zone) do
      scope = { day: "2026-12-27", view: "day", audience: alpha.id, publication: @event.training_published_at.in_time_zone.iso8601(6),
        revision: TrainingReview.new(@event).revision }
      post path, params: scope, as: :json
      assert_equal({ "remove" => 1, "restore" => 1 }, response.parsed_body)
      assert_equal "Changed", changed.reload.title
      post path, params: scope.merge(confirmed: true), as: :json
      assert_response :success
      assert_equal 2, drafts.where(title: "Team talk").count
      assert_equal 2, drafts.where(title: "Leave alone").count
      assert drafts.exists?(title: "Tomorrow")
      assert drafts.exists?(preserved.id)
      restored = drafts.where(title: "Team talk").where.not(id: preserved.id).sole
      assert_equal %w[L8A L8D], restored.codes
      assert_equal 45, restored.credit_minutes
      assert_equal "Lead", restored.instructor
      assert_equal "28 00:30", restored.ends_at.strftime("%d %R")
      assert_equal original, published.order(:id).map(&:attributes)
      post path, params: scope.merge(confirmed: true), as: :json
      assert_response :conflict
    end
  end

  test "revert rejects missing publication, invalid scopes, stale publication and viewers" do
    @event.update!(training_edition: @edition)
    post event_training_sessions_path(@event), params: { training_session: @fields }
    path = revert_event_training_schedule_path(@event)
    params = { day: "2026-12-27", view: "week", audience: "all", confirmed: true, revision: TrainingReview.new(@event.reload).revision }
    post path, params: params, as: :json
    assert_response :not_found
    post publish_event_training_schedule_path(@event), params: { revision: params[:revision], acknowledge: "1" }
    get @path, params: { draft: 1 }
    params[:publication] = css_select("[data-publication]").first["data-publication"]
    post path, params: params.merge(view: "month"), as: :json
    assert_response :bad_request
    post path, params: params.merge(audience: "unknown"), as: :json
    assert_response :not_found
    @event.reload.update!(training_published_at: 1.hour.from_now)
    post path, params: params, as: :json
    assert_response :conflict
    viewer = Person.create!(local_name: "Viewer")
    viewer.role_assignments.create!(role: "viewer", scope_type: "event", event: @event)
    @user.update!(person: viewer)
    post path, params: params, as: :json
    assert_response :forbidden
    assert_equal 1, @event.training_sessions.where(published: false).count
  end

  test "copy day preserves local overnight times, assignments and existing sessions" do
    @event.update!(training_edition: @edition, training_mode: "organization")
    flight = @event.event_organizations.create!(name: "Alpha", student_assignable: true)
    post event_training_sessions_path(@event), params: { training_session: @fields }
    post event_training_sessions_path(@event), params: { training_session: @fields.merge(code: "X12",
      start_time: "21:00", end_time: "06:00", event_organization_id: flight.id) }
    Time.use_zone(@event.meal_time_zone) do
      params = { source_day: "2026-12-27", target_day: "2026-12-28" }
      2.times do
        post copy_event_training_schedule_path(@event), params: params.merge(revision: TrainingReview.new(@event).revision)
        assert_response :redirect
        assert_equal 4, @event.training_sessions.count
      end
      night = @event.training_sessions.where(event_organization: flight).order(:starts_at).last
      assert_equal "2026-12-28 21:00", night.starts_at.strftime("%F %R")
      assert_equal "2026-12-29 06:00", night.ends_at.strftime("%F %R")
    end
  end

  test "calendar returns event-local draft blocks, live credit and conflicts with optimistic locking" do
    @event.update!(training_edition: @edition)
    get @path
    assert_select "[data-controller='training-calendar']"
    post event_training_sessions_path(@event), params: { training_session: @fields }, as: :json
    assert_response :success
    body = response.parsed_body
    row = body["sessions"].sole
    assert_equal row["id"], body["saved_id"]
    assert_equal "08:00", row["start_time"]
    assert_equal 60, body["totals"].sole["minutes"]
    path = event_training_session_path(@event, row["id"])
    patch path, params: { lock_version: 0, training_session: @fields.merge(end_time: "08:30") }, as: :json
    assert_response :success
    assert_equal 30, response.parsed_body["totals"].sole["minutes"]
    patch path, params: { lock_version: 0, training_session: @fields }, as: :json
    assert_response :conflict
    assert response.parsed_body["error"].present?
    patch path, params: { lock_version: 1, training_session: @fields.merge(credit_minutes: 70) }, as: :json
    assert_response :unprocessable_content
    assert_match(/cannot exceed/, response.parsed_body["error"])
    post event_training_sessions_path(@event), params: { training_session: @fields }, as: :json
    assert response.parsed_body["sessions"].all? { |item| item["conflict"] }
    assert_equal 0, response.parsed_body["totals"].sole["minutes"]
    delete path, params: { lock_version: 1 }, as: :json
    assert_response :success
    assert_equal 60, response.parsed_body["totals"].sole["minutes"]
    assert_not response.parsed_body["sessions"].sole["conflict"]
  end

  test "draft and published sessions remain independent and warnings require confirmation" do
    get @path
    assert_response :success
    post configure_event_training_schedule_path(@event), params: { edition_id: @edition.id }
    assert_equal @edition, @event.reload.training_edition
    get new_event_training_session_path(@event)
    assert_select "option[value=L3]"
    post event_training_sessions_path(@event), params: { training_session: @fields }
    assert_response :redirect
    get @path, params: { view: "list" }
    assert_select "article", text: /Team talk/
    token = css_select("input[name=revision]").first["value"]
    post publish_event_training_schedule_path(@event), params: { revision: token }
    assert_nil @event.reload.training_published_at
    post publish_event_training_schedule_path(@event), params: { revision: token, acknowledge: "1" }
    assert @event.reload.training_published_at
    draft = @event.training_sessions.find_by!(published: false)
    patch event_training_session_path(@event, draft), params: { lock_version: 0, training_session: @fields.merge(title: "Draft only") }
    get @path
    assert_select "article", text: /Team talk/
    get @path, params: { draft: 1, view: "list" }
    assert_select "article", text: /Draft only/
    post publish_event_training_schedule_path(@event), params: { revision: token, acknowledge: "1" }
    assert_equal "Team talk", @event.training_sessions.find_by!(published: true).title
  end

  test "all staff see drafts, only delegated staff edit and ordinary viewers see only publications" do
    @event.update!(training_edition: @edition)
    post event_training_sessions_path(@event), params: { training_session: @fields }
    staff = Person.create!(local_name: "Scheduler")
    @user.update!(person: staff)
    staff.role_assignments.create!(role: "viewer", scope_type: "event", event: @event)
    get @path
    assert_not_includes response.body, "Team talk"
    get @path, params: { draft: 1 }
    assert_response :forbidden
    @event.staff_assignments.create!(person: staff, access_approved: true)
    get @path
    assert_includes response.body, "Team talk"
    assert_select "[data-controller='training-calendar']", count: 0
    post event_training_sessions_path(@event), params: { training_session: @fields }, as: :json
    assert_response :forbidden
    assert_equal 1, @event.training_sessions.count
    get new_event_training_session_path(@event)
    assert_response :forbidden
    @event.event_permission_grants.create!(recipient: "person:#{staff.id}", capability: "manage_training", coverage: "event")
    get new_event_training_session_path(@event)
    assert_response :success
    other = Event.create!(name: "Other", organization: @event.organization, activity_director: @director)
    unit = other.event_organizations.create!(name: "Outside")
    post event_training_sessions_path(@event), params: { training_session: @fields.merge(event_organization_id: unit.id) }
    assert_response :unprocessable_content
    get new_training_edition_path
    assert_response :forbidden
  end

  test "edition creation keeps the pinned catalog intact" do
    @event.update!(training_edition: @edition)
    @user.update!(otp_secret: User.generate_otp_secret, otp_required_for_login: true)
    @director.role_assignments.create!(scope_type: "global", role: "admin")
    sign_in @user
    get new_training_edition_path
    assert_response :success
    post training_editions_path, params: { training_edition: { name: "New edition", minimums: @edition.minimums.merge("L" => "1260"),
      lessons: @edition.lessons.map { |row| row.transform_values(&:to_s) } } }
    assert_response :redirect
    assert_equal 1260, TrainingEdition.find_by!(name: "New edition").minimums["L"].to_i
    assert_equal 1200, @event.reload.training_edition.minimums["L"]
    assert_equal 71, @edition.catalog.size
  end

  test "total hours cannot substitute for a missing block, and repeating preserves daily times" do
    @event.update!(training_edition: @edition)
    [
      [ "L10", "00:00", "10:30" ], [ "A6", "10:30", "15:30" ],
      [ "F7", "15:30", "19:30" ], [ "C2", "19:30", "21:00" ]
    ].each do |code, first, last|
      post event_training_sessions_path(@event), params: { repeat_until: "2026-12-28",
        training_session: @fields.merge(code: code, start_time: first, end_time: last) }
      assert_response :redirect
    end
    assert_equal 8, @event.training_sessions.count
    result = Time.use_zone(@event.meal_time_zone) { TrainingReview.new(@event).results.fetch(nil) }
    assert_equal 2520, result.minutes["total"]
    assert_equal 180, result.minutes["C"]
    assert_includes result.gaps, "Character · 60 min short"
    assert_includes result.gaps, "27 Dec · X9 Breakfast · 0 of 15 min"
    assert_not result.gaps.any? { |gap| gap.start_with?("Total ·") }
    assert result.issues?
  end

  test "all students uses one review and published mode stays independent" do
    unit = @event.event_organizations.create!(name: "Alpha", student_assignable: true)
    post configure_event_training_schedule_path(@event), params: { edition_id: @edition.id, training_mode: "all" }
    assert_equal "all", @event.reload.training_mode
    get new_event_training_session_path(@event)
    assert_select "select[name='training_session[event_organization_id]']", count: 0
    post event_training_sessions_path(@event), params: { training_session: @fields.merge(event_organization_id: unit.id) }
    assert_response :unprocessable_content
    post event_training_sessions_path(@event), params: { training_session: @fields }
    get @path, params: { view: "list" }
    assert_select "th", text: "All students"
    assert_select "select[name=unit]", count: 0
    token = css_select("input[name=revision]").first["value"]
    post publish_event_training_schedule_path(@event), params: { revision: token, acknowledge: "1" }
    patch mode_event_training_schedule_path(@event), params: { training_mode: "organization" }
    assert_equal "organization", @event.reload.training_mode
    assert_equal "all", @event.published_training_mode
    get @path
    assert_select "th", text: "All students"
    get @path, params: { draft: 1, view: "list" }
    assert_select "th", text: "Alpha"
  end

  test "copy adds only direct draft sessions once and preserves other sessions" do
    @event.update!(training_edition: @edition)
    squadron = @event.event_organizations.create!(name: "Squadron")
    a, b = %w[Alpha Bravo].map { |name| @event.event_organizations.create!(name: name, parent: squadron, student_assignable: true) }
    [ nil, squadron, a, b ].each_with_index do |unit, index|
      post event_training_sessions_path(@event), params: { training_session: @fields.merge(event_organization_id: unit&.id, title: "Lesson #{index}") }
    end
    get @path, params: { view: "list" }
    assert_select "select[name=source_id]"
    path = copy_event_training_schedule_path(@event)
    2.times { post path, params: { source_id: a.id, target_id: b.id } }
    assert_equal [ "Lesson 2", "Lesson 3" ], @event.training_sessions.where(event_organization: b).order(:title).pluck(:title)
    post path, params: { source_id: squadron.id, target_id: b.id }
    assert_equal 5, @event.training_sessions.count
    patch mode_event_training_schedule_path(@event), params: { training_mode: "all" }
    assert_equal "organization", @event.reload.training_mode
    other = Event.create!(name: "Other", organization: @event.organization, activity_director: @director)
    outsider = other.event_organizations.create!(name: "Outside")
    post path, params: { source_id: a.id, target_id: outsider.id }
    assert_response :not_found
    assert_empty other.training_sessions
  end

  test "rotations inherit sessions and exclude conflicts, administration and travel" do
    @event.update!(training_edition: @edition)
    squadron = @event.event_organizations.create!(name: "Squadron")
    a, b = %w[Alpha Bravo].map { |name| @event.event_organizations.create!(name: name, parent: squadron, student_assignable: true) }
    add = ->(fields) { post event_training_sessions_path(@event), params: { training_session: @fields.merge(fields) } }
    add.call(credit_minutes: 45)
    add.call(code: "A1", start_time: "09:00", end_time: "09:45", event_organization_id: squadron.id)
    add.call(code: "F3", start_time: "10:00", end_time: "10:45", event_organization_id: a.id)
    add.call(code: "X10", start_time: "10:15", end_time: "10:30", event_organization_id: a.id)
    add.call(code: "C1", start_time: "10:00", end_time: "10:15", event_organization_id: b.id)
    add.call(code: "X12", start_time: "21:30", end_time: "06:00")
    add.call(code: "X10", credit_minutes: 10)
    assert_response :unprocessable_content
    results = Time.use_zone(@event.meal_time_zone) { TrainingReview.new(@event).results }
    assert_equal 90, results[a.id].minutes["total"]
    assert_equal 2, results[a.id].conflicts.size
    assert_equal 105, results[b.id].minutes["total"]
    assert_equal 510, results[b.id].by_code["X12"]
    assert_empty results[b.id].conflicts
  end

  test "tagged sessions share credit and publish with both codes" do
    @event.update!(training_edition: @edition, training_mode: "all")
    assert_equal %w[A8 A9], @edition.catalog.keys & %w[A8 A9]
    fields = @fields.except(:code).merge(codes: [ "", "L8A", "L8D", "L8A" ])
    post event_training_sessions_path(@event), params: { training_session: fields }
    assert_response :redirect
    assert_equal %w[L8A L8D], @event.training_sessions.sole.codes
    review = TrainingReview.new(@event)
    result = review.results.fetch(nil)
    assert_equal 60, result.minutes["total"]
    assert_equal 60, result.minutes["L"]
    assert_equal [ 60, 60 ], result.by_code.values_at("L8A", "L8D")
    post publish_event_training_schedule_path(@event), params: { revision: review.revision, acknowledge: "1" }
    assert_equal %w[L8A L8D], @event.training_sessions.where(published: true).sole.codes
    [ %w[L3 A1], %w[L3 UNKNOWN], %w[X9 C6A], %w[C6B C6A], [ "" ] ].each do |keys|
      post event_training_sessions_path(@event), params: { training_session: fields.merge(codes: keys) }
      assert_response :unprocessable_content
    end
  end

  test "concurrent staff meetings, sleep and mixed advisory credit" do
    @event.update!(training_edition: @edition, training_mode: "all")
    add = lambda do |keys, first, last, credit = nil|
      row = @event.training_sessions.build(codes: keys, title: keys.join("/"), credit_minutes: credit)
      row.set_times("2026-12-27", first, last)
      row.save!
    end
    Time.use_zone(@event.meal_time_zone) do
      add.call(%w[X9 C6A], "07:00", "08:30", 15)
      %w[L9D X14 X15 X16].each { |key| add.call([ key ], "19:45", "20:30") }
      add.call(%w[X12], "21:30", "06:00")
      add.call(%w[X7 STAFF], "21:30", "22:00")
      add.call(%w[X13], "22:00", "06:00")
      result = TrainingReview.new(@event).results.fetch(nil)
      assert_empty result.conflicts
      assert_equal [ 75, 15, 510, 480, 0 ], result.by_code.values_at("X9", "C6A", "X12", "X13", "X7")
      assert_equal 60, result.minutes["total"]
      add.call(%w[X14], "19:50", "20:00")
      assert_equal [ "X14", "X14" ], TrainingReview.new(@event).results.fetch(nil).conflicts.map(&:code)
    end
  end

  test "daily student routines respect each group's reception and dismissal" do
    @event.update!(training_edition: @edition, training_mode: "organization", end_date: Date.new(2026, 12, 29))
    late = @event.event_organizations.create!(name: "Late", student_assignable: true)
    early = @event.event_organizations.create!(name: "Early", student_assignable: true)
    Time.use_zone(@event.meal_time_zone) do
      add = lambda do |unit, code, day, first, last|
        row = @event.training_sessions.build(event_organization: unit, codes: code.split("/"), title: code)
        row.set_times("2026-12-#{day}", first, last)
        row.save!
      end
      add.call(late, "X1/X4", 27, "12:45", "13:30")
      add.call(early, "X1", 27, "05:30", "06:00")
      add.call(nil, "X10/STAFF", 27, "11:45", "12:30")
      add.call(nil, "X19", 29, "15:00", "15:45")
      add.call(nil, "X19/STAFF", 29, "22:00", "22:30")
      results = TrainingReview.new(@event).results
      gaps = results.fetch(late.id).gaps
      %w[L2A X5 X6 X9 X10].each do |key|
        assert_not gaps.any? { |gap| gap.start_with?("27 Dec · #{key} ") }
        assert results.fetch(early.id).gaps.any? { |gap| gap.start_with?("27 Dec · #{key} ") }
      end
      %w[L2B X7 X8 X11 X12].each do |key|
        assert_not gaps.any? { |gap| gap.start_with?("29 Dec · #{key} ") }
        assert gaps.any? { |gap| gap.start_with?("28 Dec · #{key} ") }
      end
      assert gaps.any? { |gap| gap.start_with?("29 Dec · X13 ") }
      assert gaps.any? { |gap| gap.start_with?("29 Dec · X10 ") }
      assert gaps.any? { |gap| gap.start_with?("27 Dec · X12 ") }
    end
  end
end
