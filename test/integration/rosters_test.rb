require "test_helper"
require "zip"

class RostersTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @actor = Person.create!(local_name: "Staff")
    @user = users(:one)
    @user.update!(person: @actor, otp_secret: User.generate_otp_secret, otp_required_for_login: true)
    sign_in @user
    unit = CAPWATCH::Organization.create!(orgid: "100", name: "Test Wing")
    @event = Event.create!(name: "Summer", organization: unit, activity_director: @actor)
    @other = Event.create!(name: "Other", organization: unit, activity_director: @actor)
    @squadron = @event.event_organizations.create!(name: "Squadron")
    @flight = @event.event_organizations.create!(name: "Alpha", parent: @squadron, student_assignable: true)
    @outside = @event.event_organizations.create!(name: "Bravo", student_assignable: true)
  end

  test "preview and confirm a student workbook, preserving every field and auditing changes" do
    get event_roster_path(@event)
    assert_select "form[action=?][data-turbo=false][enctype='multipart/form-data']", preview_event_roster_path(@event)
    report = upload([ row("001"), row("002", status: "Alternate") ])
    assert_no_difference "Student.count" do
      post preview_event_roster_path(@event), params: { report: report }
      assert_response :success
      assert_equal "text/html", response.media_type
      assert_select "h1", text: "Preview student import"
      assert_select "input[name=preview_token]"
      assert_not_includes response.body, "private detail"
    end
    token = css_select("input[name=preview_token]").first["value"]
    post import_event_roster_path(@event), params: { preview_token: token }
    assert_response :success
    assert_select "h1", text: "Roster refreshed"
    assert_includes response.body, "CAPID 001"
    assert_not_includes response.body, "private detail"
    assert_equal 2, @event.students.count
    student = @event.students.find_by!(registration_id: "1001")
    assert_equal "001", student.person.capid
    assert_nil student.person.user
    assert_equal "private detail", student.registration_fields["Comments"]
    assert_not_includes student.ciphertext_for(:registration_data), "private detail"
    assert_not_includes student.versions.last.object_changes.to_s, "private detail"
    assert_equal @user.id, student.versions.last.whodunnit
    assert_equal "M", student.shirt_size
    assert student.eligible?
    assert_not @event.students.find_by!(registration_id: "1002").eligible?
    assert_equal "52", @event.reload.registration_zone_experience_id
    get edit_event_student_path(@event, student)
    assert_select "dd", text: "private detail"
  ensure
    report&.close
  end

  test "standard sizes only, with a clearable override and the original export preserved" do
    import(@event, [ row("1").merge("ShirtSize" => " XXL "), row("2").merge("ShirtSize" => "Unavailable") ])
    student, unknown = @event.students.order(:registration_id)
    assert_equal "2XL", student.shirt_size
    assert_equal " XXL ", student.registration_fields["ShirtSize"]
    assert_nil unknown.effective_shirt_size
    get edit_event_student_path(@event, student)
    assert_select "select[name='student[shirt_size_override]'] option" do |options|
      assert_equal [ "", *%w[XS S M L XL 2XL 3XL 4XL] ], options.map { |option| option["value"] }
    end
    Student::SHIRT_SIZES.each { |size| assert student.update(shirt_size_override: size) }
    patch event_student_path(@event, student), params: { student: { shirt_size_override: "5XL" } }
    assert_response :unprocessable_content
    assert_equal "4XL", student.reload.effective_shirt_size
    assert_not student.update(shirt_size_override: "XXL")
    student.update!(shirt_size_override: "")
    assert_equal "2XL", student.effective_shirt_size
  end

  test "full refresh removes missing registrations only in this event and preserves manual changes" do
    import(@event, [ row("1"), row("2") ])
    import(@other, [ row("2") ])
    kept = @event.students.find_by!(registration_id: "11")
    removed = @event.students.find_by!(registration_id: "12")
    patch event_student_path(@event, kept), params: {
      student: { shirt_size_override: " xl ", event_organization_id: @flight.id }
    }
    assert_response :see_other
    import(@event, [ row("1").merge("ShirtSize" => "S"), row("3") ])
    assert_equal "S", kept.reload.shirt_size
    assert_equal "XL", kept.effective_shirt_size
    assert_equal @flight, kept.event_organization
    assert_not Student.exists?(removed.id)
    assert Person.exists?(removed.person_id)
    assert_equal 1, @other.students.count
    assert_equal 2, @event.students.count
    assert_equal "destroy", removed.versions.last.event
    assert_no_difference "PaperTrail::Version.count" do
      import(@event, [ row("1").merge("ShirtSize" => "S"), row("3") ])
    end
    import(@event, [ row("1", status: "Alternate") ])
    assert_nil kept.reload.event_organization
    assert_not kept.update(event_organization: @flight)
    patch event_student_path(@event, kept), params: { student: { shirt_size_override: "" } }
    assert_equal "M", kept.reload.effective_shirt_size
  end

  test "slotting is event-wide and bulk assignments are atomic" do
    alternate = row("1", status: "Alternate").merge("SlotScore" => " ")
    import(@event, [ alternate, row("2") ])
    patch assign_event_roster_path(@event), params: { student_ids: @event.students.ids, organization_id: @flight.id }
    assert flash[:alert]
    assert_empty @event.students.where.not(event_organization_id: nil)
    import(@event, [ alternate, row("2").merge("SlotScore" => nil) ])
    patch assign_event_roster_path(@event), params: { student_ids: @event.students.ids, organization_id: @flight.id }
    assert_equal 2, @flight.students.count
    assert_not @flight.update(student_assignable: false)
    assert_not @squadron.update(parent: @flight)
    foreign = @other.event_organizations.create!(name: "Flight", student_assignable: true)
    assert_not @flight.students.first.update(event_organization: foreign)
    assert_not @flight.students.first.update(event_organization: @squadron)
    assert_not @outside.update(parent: foreign)
    assert_not @event.staff_assignments.build(person: @actor, event_organization: foreign).valid?
  end

  test "staff see their subtree only and cannot change roster or organization access" do
    import(@event, [ row("1"), row("2"), row("3") ])
    a, b, c = @event.students.order(:registration_id)
    a.update!(event_organization: @flight)
    b.update!(event_organization: @outside)
    @event.update!(activity_director: Person.create!(local_name: "Director"))
    get event_roster_path(@event)
    assert_response :forbidden
    lead = @event.staff_assignments.create!(person: @actor, event_organization: @squadron)
    report = @event.staff_assignments.create!(person: Person.create!(local_name: "Report"), manager: lead)
    get event_roster_path(@event)
    assert_response :success
    assert_includes response.body, a.display_name
    assert_not_includes response.body, b.display_name
    assert_not_includes response.body, c.display_name
    assert_not_includes response.body, "private detail"
    get edit_event_student_path(@event, a)
    assert_response :forbidden
    patch event_student_path(@event, a), params: { student: { shirt_size_override: "XL" } }
    assert_response :forbidden
    post preview_event_roster_path(@event)
    assert_response :forbidden
    get new_event_organization_path(@event)
    assert_response :forbidden
    patch event_staff_assignment_path(@event, report), params: { staff_assignment: { event_organization_id: @outside.id } }
    assert_response :forbidden
  end

  test "event admin builds the hierarchy and assigns staff to a staff-only parent" do
    @event.update!(activity_director: Person.create!(local_name: "Director"))
    @actor.role_assignments.create!(role: "admin", scope_type: "event", event: @event)
    get new_event_organization_path(@event)
    assert_response :success
    post event_organizations_path(@event), params: {
      event_organization: { name: "Group A", student_assignable: "0" }
    }
    group = @event.event_organizations.find_by!(name: "Group A")
    patch event_organization_path(@event, @squadron), params: { event_organization: { parent_id: group.id } }
    assert_equal "Group A › Squadron › Alpha", @event.event_organizations.paths[@flight.id]
    get new_event_organization_path(@event)
    assert_select "#structure input[placeholder='Search organizations']"
    assert_select "#structure details[open]", count: 0
    assert_select "#structure > ol > li > details > ol > li > details > ol > li", text: /Alpha/
    assert_select "#structure a[href=?]", edit_event_organization_path(@event, @flight)
    post event_staff_assignments_path(@event), params: {
      staff_assignment: { identifier: @actor.id, event_organization_id: group.id }
    }
    assert_equal group, @event.staff_assignments.sole.event_organization
    delete event_organization_path(@event, group)
    assert EventOrganization.exists?(group.id)
    import(@event, [ row("1") ])
    student = @event.students.sole
    patch assign_event_roster_path(@event), params: { student_ids: [ student.id ], organization_id: @flight.id }
    assert_equal @flight, student.reload.event_organization
    @actor.role_assignments.destroy_all
    get event_path(@event)
    assert_response :success
    get event_roster_path(@event)
    assert_response :success
    assert_includes response.body, student.display_name
    assert_select "input[type=file]", count: 0
    patch assign_event_roster_path(@event), params: { student_ids: [ student.id ], organization_id: "none" }
    assert_response :forbidden
    assert_equal @flight, student.reload.event_organization
  end

  test "invalid, wrong-event, and stale previews cannot replace a roster" do
    import(@event, [ row("1") ])
    [ [], [ row("1"), row("1") ], [ row("3").merge("StaffMember" => "Yes") ],
      [ row("2").merge("ExperienceID" => "90") ] ].each do |rows|
      assert_raises(RegistrationZone::Workbook::Invalid) { import(@event, rows) }
    end
    post preview_event_roster_path(@event), params: { report: "not a file" }
    assert_redirected_to event_roster_path(@event)
    token = preview(@event, [ row("2") ]).token(@user)
    post import_event_roster_path(@other), params: { preview_token: token }
    assert_empty @other.students
    @event.students.sole.update!(shirt_size_override: "M")
    post import_event_roster_path(@event), params: { preview_token: token }
    assert_match(/changed/, flash[:alert])
    assert_equal "11", @event.students.sole.registration_id
  end

  test "preview and confirmation show roster changes without exposing private values" do
    import(@event, [ row("1"), row("2") ])
    kept = @event.students.find_by!(registration_id: "11")
    kept.update!(event_organization: @flight, shirt_size_override: "XL")
    rows = [ row("1", status: "Alternate").merge("ShirtSize" => "S", "Comments" => "confidential"), row("3") ]
    post preview_event_roster_path(@event), params: { report: upload(rows) }
    assert_report = lambda do
      assert_response :success
      assert_includes response.headers["Cache-Control"], "no-store"
      assert_select "details", text: /Removed registrations.*CAPID 2/m
      assert_select "details", text: /New registrations.*CAPID 3/m
      assert_select "li", text: /CAPID 1.*Shirt size.*M\s*→ S.*Registration status.*Slotted → Alternate/m
      assert_includes response.body, "Unassigned"
      assert_includes response.body, "T-shirt override retained · XL"
      assert_includes response.body, "Comments"
      assert_not_includes response.body, "private detail"
      assert_not_includes response.body, "confidential"
    end
    assert_report.call
    token = css_select("input[name=preview_token]").first["value"]
    post import_event_roster_path(@event), params: { preview_token: token }
    assert_report.call
  end

  test "column reordering does not count as a roster update" do
    import(@event, [ row("1") ])
    assert_empty preview(@event, [ row("1").to_a.reverse.to_h ]).updated
  end

  test "director locks current sizes, preserving overrides through refresh and auditing corrections" do
    import(@event, [ row("1"), row("2", status: "Alternate"), row("3").merge("ShirtSize" => nil) ])
    one, two, three = @event.students.order(:registration_id)
    one.update!(shirt_size_override: "XL")
    get event_roster_path(@event)
    assert_select "form[action=?]", lock_event_shirt_sizes_path(@event)
    assert_difference -> { two.versions.count }, 1 do
      patch lock_event_shirt_sizes_path(@event)
      assert_redirected_to event_shirt_sizes_path(@event)
    end
    follow_redirect!
    assert_response :success
    assert_select "select[name=student_id]"
    assert @event.reload.shirt_sizes_locked?
    assert_not @other.reload.shirt_sizes_locked?
    assert_equal "XL", one.reload.shirt_size_override
    assert_equal "M", two.reload.shirt_size_override
    assert_equal @user.id, two.versions.last.whodunnit
    get event_roster_path(@event)
    assert_includes response.body, "T-shirt sizes locked"
    assert_select "li#student_#{two.id} strong", text: "M"
    assert_no_match(/\(override\)/, response.body)
    assert_select "form[action=?]", lock_event_shirt_sizes_path(@event), count: 0
    import(@event, [ row("1"), row("2").merge("ShirtSize" => "S"), row("3"), row("4") ])
    assert_equal "S", two.reload.shirt_size
    assert_equal "M", two.effective_shirt_size
    assert_nil three.reload.effective_shirt_size
    assert_equal "M", @event.students.find_by!(registration_id: "14").shirt_size_override
    patch lock_event_shirt_sizes_path(@event)
    assert_nil three.reload.effective_shirt_size
    patch event_shirt_sizes_path(@event), params: { student_id: three.id, shirt_size_override: "XS" }
    assert_equal "XS", three.reload.effective_shirt_size
    assert_equal @user.id, three.versions.last.whodunnit
  end

  test "locking rolls back every override if the event timestamp does not persist" do
    import(@event, [ row("1") ])
    def @event.update!(attributes)
      super(attributes.except(:shirt_sizes_locked_at))
    end

    assert_raises(Event::ShirtSizeLockError) { @event.lock_shirt_sizes! }
    assert_nil @event.students.sole.shirt_size_override
    assert_not @event.reload.shirt_sizes_locked?
  end

  test "administrators need an explicit grant to lock or correct ordered sizes" do
    import(@event, [ row("1") ])
    student = @event.students.sole
    @event.update!(activity_director: Person.create!(local_name: "Director"))
    @actor.role_assignments.create!(scope_type: "global", role: "admin")
    get event_roster_path(@event)
    assert_select "form[action=?]", lock_event_shirt_sizes_path(@event), count: 0
    patch lock_event_shirt_sizes_path(@event)
    assert_response :forbidden
    @event.lock_shirt_sizes!
    get edit_event_student_path(@event, student)
    assert_select "select[name='student[shirt_size_override]']", count: 0
    patch event_student_path(@event, student), params: { student: { shirt_size_override: "XL" } }
    assert_response :forbidden
    patch event_shirt_sizes_path(@event), params: { student_id: student.id, shirt_size_override: "XS" }
    assert_response :forbidden
    patch event_student_path(@event, student), params: { student: { event_organization_id: @flight.id } }
    assert_equal @flight, student.reload.event_organization
    assert_equal "M", student.effective_shirt_size
  end

  test "delegated staff can lock and correct sizes without private roster access" do
    import(@event, [ row("1") ])
    student = @event.students.sole
    @event.update!(activity_director: Person.create!(local_name: "Director"))
    @event.staff_assignments.create!(person: @actor, access_approved: true)
    grant = @event.event_permission_grants.new(recipient: "person:#{@actor.id}", capability: "lock_shirt_sizes", coverage: "unit")
    assert_not grant.valid?
    grant.update!(coverage: "event")
    get event_roster_path(@event)
    assert_response :forbidden
    patch lock_event_shirt_sizes_path(@event)
    assert_redirected_to event_shirt_sizes_path(@event)
    follow_redirect!
    assert_not_includes response.body, "private detail"
    patch event_shirt_sizes_path(@event), params: { student_id: student.id, shirt_size_override: "XXL" }
    assert_response :unprocessable_content
    patch event_shirt_sizes_path(@event), params: { student_id: student.id, shirt_size_override: "2XL" }
    assert_equal "2XL", student.reload.effective_shirt_size
    grant.destroy!
    patch event_shirt_sizes_path(@event), params: { student_id: student.id, shirt_size_override: "L" }
    assert_response :forbidden
  end

  private
    def row(id, status: "Slotted")
      { "RegistrantsCAPID" => id, "RegistrationID" => "1#{id}", "ExperienceID" => "52", "EventName" => "Summer",
        "NameFirst" => "Example", "NameLast" => "Student#{id}", "Rank" => "C/Amn", "ShirtSize" => " M ",
        "RegistrationStatus" => status, "StaffMember" => "No", "Slotted" => nil, "SlotScore" => "0",
        "SlottingPreferenceNumber" => nil, "Comments" => "private detail" }
    end

    def preview(event, rows)
      RegistrationZone::Refresh.new(event, RegistrationZone::Workbook.new(rows))
    end

    def import(event, rows)
      RegistrationZone::Refresh.confirm!(event, @user, preview(event, rows).token(@user))
    end

    def upload(rows)
      xml = Nokogiri::XML::Builder.new do |doc|
        doc.worksheet do
          doc.sheetData do
            [ rows.first.keys, *rows.map(&:values) ].each_with_index do |values, i|
              doc.row(r: i + 1) do
                values.each_with_index do |value, j|
                  doc.c(r: "#{(65 + j).chr}#{i + 1}", t: "inlineStr") { doc.is { doc.t(value) } }
                end
              end
            end
          end
        end
      end
      buffer = Zip::OutputStream.write_buffer do |zip|
        zip.put_next_entry("xl/worksheets/sheet1.xml")
        zip.write(xml.to_xml)
      end
      Rack::Test::UploadedFile.new(buffer, "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        true, original_filename: "students.xlsx")
    end
end
