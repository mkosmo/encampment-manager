class AccountProvisionsController < ApplicationController
  before_action :load_context
  rescue_from AccountBatch::Invalid, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique, with: :unavailable

  def new
    person = eligible_people.find(params.expect(:person_id))
    prepare(person)
  end

  def review
    prepare(candidate)
    render :new
  end

  def create
    prepare(candidate)
    unless current_user.verify_security_credentials(params[:current_password], params[:current_otp])
      flash.now[:alert] = "Check your credentials."
      return render :new, status: :unprocessable_content
    end

    Person.transaction do
      current_user.reload
      raise Pundit::NotAuthorizedError if current_user.needs_two_factor_setup?

      @event&.lock!
      @person = candidate(lock: true)
      @person.save! if @person.new_record?
      raise Pundit::NotAuthorizedError unless eligible_people.exists?(id: @person.id)

      invitation = AccountInvitation.lock.find_by(person: @person)
      prepare(@person)
      raise AccountBatch::Invalid unless @email == params.expect(:email)

      @temporary_password = SecureRandom.base58(20)
      @account = User.new(person: @person, email: @email, password: @temporary_password,
        temporary_password_expires_at: 24.hours.from_now)
      @account.skip_confirmation!
      @account.save!
      invitation.update!(status: "revoked", generation: invitation.generation + 1) if invitation&.pending?
    end
    render :created, status: :created
  end

  private
    def load_context
      response.headers["Cache-Control"] = "private, no-store"
      response.headers["Referrer-Policy"] = "no-referrer"
      if params[:event_id].present?
        @event = authorize Event.friendly.find(params.expect(:event_id)), :manage_roster?
      else
        authorize Person, :index?, policy_class: AccountPolicy
      end
      @accounts_path = accounts_path(event_id: @event&.to_param)
    end

    def eligible_people
      return AccountPolicy::DirectorScope.new(current_user, @event).resolve if @event

      AccountPolicy::Scope.new(current_user, Person.all).resolve
    end

    def candidate(lock: false)
      capid = params.expect(:capid).strip
      if @event
        return eligible_people.lock(lock).find_by(capid: capid) || raise(Pundit::NotAuthorizedError)
      end

      person = Person.lock(lock).find_by(capid: capid)
      if person
        raise Pundit::NotAuthorizedError unless AccountPolicy.new(current_user, person).manage?
        return person
      end

      member = AccountPolicy::Scope.new(current_user, Person.all).members.find_by(capid: capid)
      raise AccountBatch::Invalid unless member

      Person.new(capid: member.capid)
    end

    def prepare(person)
      @person = person
      @email = InvitationAddress.lookup([ person.capid ])[person.capid]
      raise AccountBatch::Invalid if @email.blank? || person.user
    end

    def unavailable
      redirect_to @accounts_path, status: :see_other,
        alert: "Cannot provision this member. Check account status and the unique primary CAPWATCH email."
    end
end
