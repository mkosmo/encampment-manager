require "test_helper"

class SysopTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @admin = users(:one)
    @admin.update!(person: Person.create!(local_name: "Admin"), otp_required_for_login: true, otp_secret: User.generate_otp_secret)
    @admin.person.role_assignments.create!(scope_type: "global", role: "admin")
    @user = users(:two)
    @user.update!(person: Person.create!(local_name: "Operator"))
  end

  test "guest and global admin cannot browse or manage jobs without Sysop" do
    get mission_control_jobs_path
    assert_redirected_to new_user_session_path
    sign_in @admin
    get "/events"
    assert_response :success
    assert_select "a[href=?]", mission_control_jobs_path, count: 0
    get mission_control_jobs_path
    assert_response :forbidden
    post "/admin/jobs/applications/example/jobs/123/discard"
    assert_response :forbidden
  end

  test "global admin grants and revokes audited queue access without granting admin rights" do
    sign_in @admin
    get role_assignments_path
    assert_select "option[value=sysop]"
    post role_assignments_path, params: { role_assignment: { target: "global", role: "sysop", identifier: @user.person_id } }
    assert_redirected_to role_assignments_path
    grant = @user.person.role_assignments.find_by!(role: "sysop")
    assert_equal @admin.id, grant.versions.last.whodunnit
    TwoFactorRules.update!([])
    sign_in @user
    get mission_control_jobs_path
    assert_redirected_to "/two_factor/new"

    @user.update!(otp_required_for_login: true, otp_secret: User.generate_otp_secret)
    sign_in @user
    get "/events"
    assert_response :success
    assert_select "a[href=?][data-turbo=false]", mission_control_jobs_path, text: "Mission Control"
    assert_not RoleAccess.new(@user).administrator?
    get role_assignments_path
    assert_response :forbidden
    get mission_control_jobs_path
    assert_response :success
    assert_includes response.headers["Cache-Control"], "no-store"
    assert_select "title", /Mission Control/
    assert_select "footer .disclosure"
    get "/admin/jobs/failed/jobs"
    assert_response :success

    sign_in @admin
    delete "/role_assignments/#{grant.id}"
    assert_redirected_to role_assignments_path
    sign_in @user
    get mission_control_jobs_path
    assert_response :forbidden
  end

  test "organization admins cannot grant Sysop at any scope" do
    org = CAPWATCH::Organization.create!(orgid: "110", name: "Wing")
    @admin.person.role_assignments.destroy_all
    @admin.person.role_assignments.create!(role: "admin", scope_type: "organization", organization: org)
    sign_in @admin
    get role_assignments_path
    assert_select "option[value=sysop]", count: 0
    [ "global", "organization:110" ].each do |target|
      post role_assignments_path, params: { role_assignment: { target: target, role: "sysop", identifier: @user.person_id } }
      assert_response :forbidden
    end
    assert_not @user.person.role_assignments.new(role: "sysop", scope_type: "organization", organization: org).valid?
  end

  test "sensitive positional arguments are hidden from the dashboard" do
    helper = Object.new.extend(MissionControl::Jobs::JobsHelper)
    job = Struct.new(:job_class_name, :serialized_arguments).new("AccountHelpJob", [ "password", "private reference" ])
    assert_equal "[FILTERED]", helper.job_arguments(job)
  end
end
