class AccountBatch
  class Invalid < StandardError; end
  TRANSITIONS = { "disable" => "disabled", "archive" => "archived", "restore" => "enabled" }.freeze
  INVITATION_ACTIONS = %w[invite resend revoke].freeze
  ACTIONS = (INVITATION_ACTIONS + TRANSITIONS.keys).freeze

  def initialize(actor, operation, ids, event: nil)
    @actor = actor
    @operation = operation
    @ids = ids.uniq.sort
    @event = event
    raise Invalid, "Select between 1 and 100 people." unless @ids.size.between?(1, 100)
    raise Invalid, "Choose a valid action." unless ACTIONS.include?(operation)
    if operation.in?(%w[invite resend]) && !AccountInvitation.delivery_configured?
      raise Invalid, "Configure email delivery before inviting people."
    end
  end

  def self.staff(event)
    Person.where(id: event.staff_assignments.select(:person_id)).or(Person.where(id: event.activity_director_id))
  end

  def call
    deliveries = []
    PaperTrail.request(whodunnit: @actor.id.to_s) do
      Person.transaction do
        targets = authorized_targets
        if TRANSITIONS.key?(@operation)
          change_accounts
        else
          invitations = AccountInvitation.where(person_id: @ids).lock.index_by(&:person_id)
          addresses = InvitationAddress.lookup(targets.map(&:capid)) unless @operation == "revoke"
          targets.each do |person|
            invitation = invitations[person.id]
            if @operation == "revoke"
              raise Invalid, "Select pending invitations." unless invitation&.pending?
              if @director_event && (invitation.inviter_id != @actor.id || invitation.director_event_id != @director_event.id)
                raise Pundit::NotAuthorizedError
              end
              invitation.update!(status: "revoked", generation: invitation.generation + 1)
            else
              invitation = issue(person, invitation, addresses[person.capid])
              deliveries << [ invitation.id, invitation.generation ]
            end
          end
        end
      end
    end
    ActiveRecord.after_all_transactions_commit do
      deliveries.each { |id, generation| AccountInvitationJob.perform_later(id, generation) }
    end
    @ids.size
  end

  private
    def authorized_targets
      @actor.reload
      raise Pundit::NotAuthorizedError if @actor.needs_two_factor_setup?
      @director_event = @event if @event && !RoleAccess.new(@actor).events(:admin).exists?(@event.id)
      if @director_event
        raise Pundit::NotAuthorizedError unless INVITATION_ACTIONS.include?(@operation)
        scope = AccountPolicy::DirectorScope.new(@actor, @director_event).resolve
      else
        scope = AccountPolicy::Scope.new(@actor, Person.all).resolve
        scope = scope.where(id: self.class.staff(@event).select(:id)) if @event
      end
      targets = scope.where(id: @ids).order(:id).lock.preload(:user).to_a
      raise Pundit::NotAuthorizedError unless targets.map(&:id).sort == @ids
      targets
    end

    def issue(person, invitation, address)
      expected = invitation&.pending? ? "resend" : "invite"
      if person.user || !address || expected != @operation
        raise Invalid, "Check primary emails and invitation status. No invitations were sent."
      end
      invitation ||= AccountInvitation.new(person: person)
      invitation.update!(inviter: @actor, director_event: @director_event, email: address, status: "queued",
        generation: invitation.generation + 1, expires_at: 72.hours.from_now)
      invitation
    end

    def change_accounts
      accounts = User.where(person_id: @ids).order(:id).lock.to_a
      raise Invalid, "Select existing accounts only." unless accounts.size == @ids.size
      state = TRANSITIONS.fetch(@operation)
      accounts.each do |account|
        if account.account_state == state || (account.account_state == "archived" && state == "disabled")
          raise Invalid, "Select accounts eligible for this action."
        end
        account.update!(account_state: state, remember_created_at: nil,
          otp_session_version: account.otp_session_version + 1, reset_password_token: nil, reset_password_sent_at: nil)
      end
    end
end
