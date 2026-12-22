class AccountsController < ApplicationController
  before_action :load_context
  rescue_from AccountBatch::Invalid, with: :invalid_batch
  rescue_from ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique, with: :conflict

  def index
    if @director_only
      people = policy_scope(@event, policy_scope_class: AccountPolicy::DirectorScope)
    else
      @can_invite_by_capid = RoleAccess.new(current_user).organizations(:admin).exists?
      people = policy_scope(Person, policy_scope_class: AccountPolicy::Scope)
      people = people.where(id: AccountBatch.staff(@event).select(:id)) if @event
    end
    people = filtered(people.left_joins(:capwatch_member, :user, :account_invitation))
    limit = params[:limit].to_s.to_i.presence_in([ 25, 50, 100 ]) || 25
    count = people.count
    @pagy = Pagy::Offset.new(count: count, limit: limit, page: [ params[:page].to_s.to_i, 1 ].max)
    @pagy = Pagy::Offset.new(count: count, limit: limit, page: @pagy.last) unless @pagy.in_range?
    @people = people.order("capwatch_members.name_last", "capwatch_members.name_first", "people.id")
      .preload(:user, :account_invitation, :capwatch_member).limit(limit).offset(@pagy.offset).to_a
    @issues = {}
    @emails = InvitationAddress.lookup(@people.map(&:capid), issues: @issues)
  end

  def create
    operation = params.expect(:operation)
    count = AccountBatch.new(current_user, operation, params.expect(person_ids: []), event: @event).call
    redirect_to accounts_path(event_id: @event&.to_param), notice: "#{operation.capitalize} processed for #{count} people.", status: :see_other
  end

  def invite
    Person.transaction do
      member = AccountPolicy::Scope.new(current_user, Person.all).members.find_by(capid: params.expect(:capid).strip)
      raise AccountBatch::Invalid, "No eligible member found. For event staff, use the event filter." unless member
      person = Person.find_or_create_by!(capid: member.capid)
      AccountBatch.new(current_user, "invite", [ person.id ]).call
    end
    redirect_to accounts_path, notice: "Invitation queued.", status: :see_other
  end

  private
    def load_context
      response.headers["Cache-Control"] = "no-store"
      @events = RoleAccess.new(current_user).events(:admin).order(:name)
      if params[:event_id].present? && action_name != "invite"
        @event = authorize Event.friendly.find(params.expect(:event_id)), :manage_roster?
        @director_only = !policy(@event).update?
      else
        authorize Person, :index?, policy_class: AccountPolicy
      end
    end

    def filtered(people)
      if params[:account_search].present?
        term = "%#{Person.sanitize_sql_like(params[:account_search].to_s.strip.first(100))}%"
        people = people.where(<<~SQL, term: term)
          concat_ws(' ', people.capid, people.local_name, capwatch_members.rank,
            capwatch_members.name_first, capwatch_members.name_last, capwatch_members.wing,
            capwatch_members.unit, users.email, account_invitations.email) ILIKE :term
          OR people.capid IN (
            SELECT capid FROM capwatch_member_contacts
            WHERE upper(btrim(record_type)) = 'EMAIL' AND upper(btrim(priority)) = 'PRIMARY'
              AND do_not_contact IS NOT TRUE AND contact ILIKE :term
          )
        SQL
      end
      case params[:state]
      when "enabled", "disabled", "archived" then people.where(users: { account_state: params[:state] })
      when "invited" then people.where(users: { id: nil }).where(account_invitations: { status: %w[queued sent failed blocked] })
      when "new" then people.where(users: { id: nil }, account_invitations: { status: [ nil, "revoked" ] })
      when "admins" then people.where(id: RoleAssignment.where(role: "admin").select(:person_id))
      else people
      end
    end

    def invalid_batch(error)
      redirect_to accounts_path(event_id: @event&.to_param), alert: error.message, status: :see_other
    end

    def conflict
      redirect_to accounts_path(event_id: @event&.to_param), alert: "Check for existing accounts or conflicting invitations.", status: :see_other
    end
end
