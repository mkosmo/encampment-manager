require "test_helper"

class AccountManagementTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper

  setup do
    @actor = users(:one)
    @actor.update!(person: Person.create!(local_name: "Operator"), otp_required_for_login: true,
      otp_secret: User.generate_otp_secret)
    @wing = CAPWATCH::Organization.create!(orgid: "100", name: "Test Wing")
    @unit = CAPWATCH::Organization.create!(orgid: "101", next_level: 100, name: "Test Unit")
    @actor.person.role_assignments.create!(role: "admin", scope_type: "organization", orgid: "100")
    @event = Event.create!(organization: @unit, name: "Training", activity_director: @actor.person)
    @person = Person.create!(capid: "00981")
    CAPWATCH::Member.create!(capid: @person.capid, orgid: "101", name_first: "Avery", name_last: "Example")
    @contact = CAPWATCH::MemberContact.create!(capid: @person.capid, record_type: "EMAIL", priority: "PRIMARY",
      contact: "avery@example.org")
    @event.staff_assignments.create!(person: @person)
    sign_in @actor
  end

  test "activity directors invite, resend and revoke from their event without administrator access" do
    @actor.person.role_assignments.destroy_all
    get event_path(@event)
    assert_select "a[href=?]", accounts_path(event_id: @event.to_param), text: "Staff accounts"
    get accounts_path(event_id: @event.to_param)
    assert_response :success
    assert_select "select[name=operation] option[value=invite]"
    assert_select "select[name=operation] option[value=disable]", count: 0
    assert_select "form[action=?]", invite_accounts_path, count: 0
    args = { event_id: @event.to_param, person_ids: [ @person.id ] }
    post accounts_path, params: args.merge(operation: "invite")
    assert_response :see_other
    invitation = @person.reload.account_invitation
    assert_equal @event, invitation.director_event
    assert_equal @actor.id, invitation.versions.last.whodunnit
    assert invitation.available?
    AccountInvitationJob.perform_now(invitation.id, invitation.generation)
    assert_equal "sent", invitation.reload.status
    post accounts_path, params: args.merge(operation: "resend")
    assert_equal 2, invitation.reload.generation
    post accounts_path, params: args.merge(operation: "revoke")
    assert_equal "revoked", invitation.reload.status
  end

  test "director provisioning checks credentials, preserves event context and audits the actor" do
    @actor.person.role_assignments.destroy_all
    @actor.update!(password: "director-passphrase")
    sign_in @actor
    get accounts_path(event_id: @event.to_param)
    path = new_account_provision_path(event_id: @event.to_param, person_id: @person.id)
    assert_select "a[href=?]", path
    get path
    assert_select "input[name=event_id][value=?]", @event.to_param
    args = { event_id: @event.to_param, capid: @person.capid, email: @contact.contact, current_password: "director-passphrase" }
    post account_provisions_path, params: args
    assert_response :unprocessable_content
    assert_no_enqueued_jobs do
      post account_provisions_path, params: args.merge(current_otp: @actor.current_otp)
    end
    assert_response :created
    assert_select "a[href=?]", accounts_path(event_id: @event.to_param), text: "Done"
    account = @person.reload.user
    assert account.valid_password?(css_select("#temporary-password").first.text)
    assert_equal @actor.id, account.versions.first.whodunnit
    assert account.temporary_password_expires_at.future?
    %w[disable archive restore].each do |operation|
      post accounts_path, params: { event_id: @event.id, person_ids: [ @person.id ], operation: operation }
      assert_response :forbidden
    end
    assert_equal "enabled", account.reload.account_state
  end

  test "director access cannot extend to other events, nonstaff or broader privileges" do
    @actor.person.role_assignments.destroy_all
    other = Event.create!(organization: @unit, name: "Other", activity_director: Person.create!(local_name: "Other"))
    outsider = Person.create!(capid: "00881")
    get accounts_path(event_id: other.to_param)
    assert_response :forbidden
    post invite_accounts_path, params: { event_id: @event.id, capid: @person.capid }
    assert_response :forbidden
    post account_provisions_path, params: { event_id: @event.id, capid: outsider.capid }
    assert_response :forbidden
    post accounts_path, params: { event_id: @event.id, person_ids: [ @person.id, outsider.id ], operation: "invite" }
    assert_response :forbidden
    assert_empty AccountInvitation.all
    @person.role_assignments.create!(scope_type: "global", role: "admin")
    post account_provisions_path, params: { event_id: @event.id, capid: @person.capid }
    assert_response :forbidden
    @person.role_assignments.destroy_all
    other.staff_assignments.create!(person: @person)
    post account_provisions_path, params: { event_id: @event.id, capid: @person.capid }
    assert_response :forbidden
  end

  test "a director cannot revoke another sender's invitation and access is rechecked before delivery" do
    post invite_accounts_path, params: { capid: @person.capid }
    invitation = @person.reload.account_invitation
    @actor.person.role_assignments.destroy_all
    args = { event_id: @event.id, person_ids: [ @person.id ] }
    post accounts_path, params: args.merge(operation: "revoke")
    assert_response :forbidden
    post accounts_path, params: args.merge(operation: "resend")
    assert invitation.reload.available?
    @event.staff_assignments.destroy_all
    assert_not invitation.reload.available?
    AccountInvitationJob.perform_now(invitation.id, invitation.generation)
    assert_equal "blocked", invitation.reload.status
  end

  test "manual provisioning revokes invitations, audits the actor and requires a private password first" do
    post invite_accounts_path, params: { capid: @person.capid }
    invitation = @person.reload.account_invitation
    token = invitation.generate_token_for(:activation)
    get accounts_path
    assert_select "a[href=?]", new_account_provision_path(person_id: @person.id)
    get new_account_provision_path(person_id: @person.id)
    assert_response :success
    assert_select "input[name=current_otp]"
    @actor.update!(password: "admin-passphrase")
    sign_in @actor
    credentials = { capid: @person.capid, email: @contact.contact, current_password: "admin-passphrase" }
    assert_no_difference "User.count" do
      post account_provisions_path, params: credentials
      assert_response :unprocessable_content
    end
    assert_no_enqueued_jobs do
      post account_provisions_path, params: credentials.merge(current_otp: @actor.current_otp)
    end
    assert_response :created
    assert_includes response.headers["Cache-Control"], "no-store"
    temporary = css_select("#temporary-password").first.text
    account = @person.reload.user
    assert account.valid_password?(temporary)
    assert_not account.active_for_authentication?
    assert_equal @actor.id, account.versions.first.whodunnit
    assert_not_includes account.versions.first.object_changes, temporary
    assert_not_includes account.versions.first.object_changes, "encrypted_password"
    assert_equal "revoked", invitation.reload.status
    assert_equal @actor.id, invitation.versions.last.whodunnit
    assert_nil AccountInvitation.find_by_token_for(:activation, token)
    assert_no_difference "User.count" do
      post account_provisions_path, params: credentials
      assert_redirected_to accounts_path
    end
    sign_out @actor
    login = { user: { email: @person.capid, password: temporary, remember_me: "1" } }
    post user_session_path, params: login
    assert_redirected_to initial_password_path
    follow_redirect!
    assert_select "input[autocomplete=new-password]", count: 2
    get events_path
    assert_redirected_to new_user_session_path
    patch initial_password_path, params: { password: temporary, password_confirmation: temporary }
    assert_response :unprocessable_content
    patch initial_password_path, params: { password: "new-private-pass", password_confirmation: "new-private-pass" }
    assert_response :redirect
    assert account.reload.active_for_authentication?
    assert_nil account.temporary_password_expires_at
    assert account.valid_password?("new-private-pass")
    assert_not account.valid_password?(temporary)
    assert account.versions.any? { |v| v.whodunnit == account.id && v.changeset.key?("password_changed_at") }
  end

  test "manual provisioning enforces administrator scope and unique primary addresses" do
    @person.role_assignments.create!(role: "admin", scope_type: "global")
    post account_provisions_path, params: { capid: @person.capid }
    assert_response :forbidden
    @person.role_assignments.destroy_all
    @contact.update!(do_not_contact: true)
    post review_account_provisions_path, params: { capid: @person.capid }
    assert_redirected_to accounts_path
    @actor.person.role_assignments.destroy_all
    post account_provisions_path, params: { capid: @person.capid }
    assert_response :forbidden
    assert_nil @person.reload.user
  end

  test "replacing a temporary password leaves required MFA enrollment in force" do
    @person.role_assignments.create!(role: "admin", scope_type: "event", event: @event)
    account = User.new(person: @person, email: @contact.contact, password: "temporary-test",
      temporary_password_expires_at: 1.hour.from_now)
    account.skip_confirmation!
    account.save!
    sign_out @actor
    post user_session_path, params: { user: { email: @contact.contact, password: "temporary-test" } }
    assert_redirected_to initial_password_path
    patch initial_password_path, params: { password: "new-password", password_confirmation: "new-password" }
    get events_path
    assert_redirected_to new_two_factor_path
  end

  test "temporary credentials expire and regular email recovery clears the restriction" do
    account = User.new(person: @person, email: @contact.contact, password: "temporary-test",
      temporary_password_expires_at: 1.minute.from_now)
    account.skip_confirmation!
    account.save!
    sign_out @actor
    login = { user: { email: @person.capid, password: "temporary-test" } }
    post user_session_path, params: login
    assert_redirected_to initial_password_path
    travel 2.minutes do
      patch initial_password_path, params: { password: "new-password", password_confirmation: "new-password" }
      assert_redirected_to new_user_session_path
      post user_session_path, params: login
      assert_response :unprocessable_content
      assert account.reload.reset_password("email-password", "email-password")
      assert account.active_for_authentication?
    end
  end

  test "even a global admin cannot select themselves through an event filter" do
    @actor.person.role_assignments.create!(role: "admin", scope_type: "global")
    post accounts_path, params: { event_id: @event.id, person_ids: [ @actor.person_id ], operation: "archive" }
    assert_response :forbidden
    assert_equal "enabled", @actor.reload.account_state
  end

  test "an event administrator can invite their staff but cannot select another event or another admin outside it" do
    @actor.person.role_assignments.destroy_all
    @actor.person.role_assignments.create!(role: "admin", scope_type: "event", event: @event)
    hidden = Person.create!(local_name: "Elsewhere")
    hidden.role_assignments.create!(role: "admin", scope_type: "organization", orgid: "100")
    get accounts_path(event_id: @event.id, account_search: "avery@example.org")
    assert_select "input[name='person_ids[]']", count: 1
    assert_no_match "Elsewhere", response.body
    post accounts_path, params: { event_id: @event.id, person_ids: [ hidden.id ], operation: "archive" }
    assert_response :forbidden
    post accounts_path, params: { event_id: @event.id, person_ids: [ @person.id ], operation: "invite" }
    assert_response :see_other
    record = @person.reload.account_invitation
    @actor.person.role_assignments.destroy_all
    assert_no_difference "ActionMailer::Base.deliveries.size" do
      AccountInvitationJob.perform_now(record.id, record.generation)
    end
    assert_equal "blocked", record.reload.status
    assert_equal @actor.id, record.versions.last.whodunnit
    get accounts_path
    assert_response :forbidden
  end

  test "single invitation creates a person, expires and cannot be replayed" do
    CAPWATCH::Member.create!(capid: "003", orgid: "101")
    CAPWATCH::MemberContact.create!(capid: "003", record_type: "EMAIL", priority: "PRIMARY", contact: "single@example.org")
    assert_difference "Person.count", 1 do
      post invite_accounts_path, params: { capid: "003" }
    end
    person = Person.find_by!(capid: "003")
    assert_equal @actor.id, person.versions.first.whodunnit
    invitation = person.account_invitation
    token = invitation.generate_token_for(:activation)
    sign_out @actor
    travel 73.hours do
      assert_no_difference "User.count" do
        post activation_path, params: { token: token, password: "unique-password", password_confirmation: "unique-password" }
      end
      assert_redirected_to root_path
    end
  end

  test "password changes are audited without storing password hashes" do
    user = users(:two)
    PaperTrail.request(whodunnit: user.id) { user.update!(password: "new-test-password") }
    version = user.versions.last
    assert_equal user.id, version.whodunnit
    assert_includes version.object_changes, "password_changed_at"
    assert_not_includes version.object_changes, "encrypted_password"
  end

  test "multiple positions yield one selectable person and one invitation" do
    @event.staff_assignments.create!(person: @person, title: "Second duty")
    get accounts_path(event_id: @event.id, account_search: "Avery")
    assert_response :success
    assert_select "input[name='person_ids[]']", count: 1
    assert_enqueued_jobs 1, only: AccountInvitationJob do
      post accounts_path, params: { event_id: @event.id, operation: "invite", person_ids: [ @person.id, @person.id ] }
    end
    invitation = @person.reload.account_invitation
    assert_equal @actor.id, invitation.versions.first.whodunnit
    AccountInvitationJob.perform_now(invitation.id, invitation.generation)
    assert_equal "sent", invitation.reload.status
    assert_equal [ @contact.contact ], ActionMailer::Base.deliveries.last.to
    token = invitation.generate_token_for(:activation)
    sign_out @actor
    get activation_path(token: token)
    assert_response :success
    assert_equal "strict-origin", response.headers["Referrer-Policy"]
    post activation_path, params: { token: token, password: "unique-password", password_confirmation: "unique-password" }
    assert_redirected_to new_user_session_path
    assert @person.reload.user.confirmed?
    assert_equal "accepted", invitation.reload.status
    assert_not invitation.available?
    assert_not_includes invitation.versions.to_json, token
    assert_nil AccountInvitation.find_by_token_for(:activation, token)
  end

  test "parent and secondary contacts do not block a unique primary personal email" do
    CAPWATCH::MemberContact.create!(capid: "222", record_type: "EMAIL", priority: "SECONDARY", contact: "AVERY@example.org")
    CAPWATCH::MemberContact.create!(capid: "333", record_type: "CADET PARENT EMAIL", priority: "PRIMARY", contact: @contact.contact)
    get accounts_path
    assert_not_includes response.body, "Shared email"
    assert_difference "AccountInvitation.count", 1 do
      post invite_accounts_path, params: { capid: @person.capid }
    end
    assert @person.reload.account_invitation.available?
  end

  test "existing account emails remain unavailable for invitations" do
    @contact.update!(contact: users(:two).email.upcase)
    get accounts_path
    assert_includes response.body, "Email already linked"
    assert_no_difference "AccountInvitation.count" do
      post invite_accounts_path, params: { capid: @person.capid }
    end
  end

  test "shared primary and missing addresses cannot be invited" do
    CAPWATCH::MemberContact.create!(capid: "222", record_type: " email ",
      priority: " primary ", contact: " AVERY@example.org ")
    get accounts_path
    assert_includes response.body, "Shared email"
    assert_no_difference "AccountInvitation.count" do
      post invite_accounts_path, params: { capid: @person.capid }
      @contact.destroy!
      post invite_accounts_path, params: { capid: @person.capid }
    end
  end

  test "revocation and changed contact information invalidate links" do
    post invite_accounts_path, params: { capid: @person.capid }
    invitation = @person.reload.account_invitation
    old = invitation.generate_token_for(:activation)
    post accounts_path, params: { person_ids: [ @person.id ], operation: "resend" }
    assert_nil AccountInvitation.find_by_token_for(:activation, old)
    @contact.update!(contact: "changed@example.org")
    assert_not invitation.reload.available?
    post accounts_path, params: { person_ids: [ @person.id ], operation: "revoke" }
    assert_equal "revoked", invitation.reload.status
  end

  test "archive disables an administrator and restores without deleting their grants" do
    target = users(:two)
    target.update!(person: @person)
    @person.role_assignments.create!(scope_type: "organization", orgid: "101", role: "admin")
    %w[disable archive restore].each do |operation|
      previous = target.authenticatable_salt
      post accounts_path, params: { person_ids: [ @person.id ], operation: operation }
      assert_response :see_other
      assert_equal operation == "restore", target.reload.active_for_authentication?
      assert_not_equal previous, target.authenticatable_salt
      assert_equal @actor.id, target.versions.last.whodunnit
    end
    assert_equal 1, @person.role_assignments.count
  end

  test "rejects the whole batch on self, outside event or broader grant" do
    outside = Person.create!(local_name: "Other")
    unit = CAPWATCH::Organization.create!(orgid: "102")
    Event.create!(name: "Outside", activity_director: outside, organization: unit)
    @event.staff_assignments.create!(person: outside)
    [ @actor.person_id, outside.id ].each do |id|
      post accounts_path, params: { event_id: @event.id, person_ids: [ @person.id, id ], operation: "invite" }
      assert_response :forbidden
    end
    @person.role_assignments.create!(scope_type: "global", role: "viewer")
    post accounts_path, params: { person_ids: [ @person.id ], operation: "invite" }
    assert_response :forbidden
    assert_empty AccountInvitation.all
  end
end
