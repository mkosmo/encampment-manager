class Users::SessionsController < Devise::SessionsController
  # Keep Warden from consuming a code or setting a session during the password step.
  skip_before_action :allow_params_authentication!, only: :create
  prepend_before_action :require_no_authentication, only: %i[verification verify cancel_verification initial_password set_initial_password]
  before_action :no_store

  def cancel_verification
    session.delete(:pending_login)
    redirect_to new_user_session_path, status: :see_other
  end

  def create
    session.delete(:pending_login)
    session.delete(:initial_password)
    credentials = sign_in_params
    user = User.find_for_database_authentication(email: credentials[:email])
    password = credentials[:password]
    if user.nil?
      # Match Devise's password hashing cost for unknown accounts and discard the digest.
      Devise::Encryptor.digest(User, password) if password.is_a?(String)
      return reject_password
    end

    valid = user.valid_for_authentication? { password.is_a?(String) && password.present? && user.valid_password?(password) }
    return reject_password unless valid
    if user.temporary_password_usable?
      session[:initial_password] = user.generate_token_for(:login_challenge)
      return redirect_to initial_password_path, status: :see_other
    end
    return reject_password(user.inactive_message) unless user.active_for_authentication?

    remember = Devise::TRUE_VALUES.include?(credentials[:remember_me])
    return finish_login(user, remember) unless user.otp_required_for_login?

    session[:pending_login] = { "token" => user.generate_token_for(:login_challenge), "remember" => remember }
    redirect_to user_verification_path, status: :see_other
  end

  def initial_password
    expire_initial_password unless initial_user(User)
  end

  def set_initial_password
    User.transaction do
      user = initial_user(User.lock)
      unless user
        expire_initial_password
        next
      end

      changed = PaperTrail.request(whodunnit: user.id.to_s) do
        user.reset_password(params.expect(:password), params.expect(:password_confirmation))
      end
      if changed
        session.delete(:initial_password)
        finish_login(user, false)
      else
        flash.now[:alert] = user.errors.full_messages.to_sentence
        render :initial_password, status: :unprocessable_content
      end
    end
  end

  def verification
    expire_challenge unless pending_user(User)
  end

  def verify
    User.transaction do
      user = pending_user(User.lock)
      if !user
        expire_challenge
      elsif user.valid_for_authentication? { user.validate_and_consume_otp!(params[:otp_attempt]) }
        finish_login(user, session.fetch(:pending_login).fetch("remember"))
      elsif user.access_locked?
        expire_challenge
      else
        flash.now[:alert] = "That code was invalid or already used. Try a new code."
        render :verification, status: :unprocessable_content
      end
    end
  end

  private
    def initial_user(scope)
      token = session[:initial_password]
      user = scope.find_by_token_for(:login_challenge, token) if token
      user if user&.temporary_password_usable?
    end

    def expire_initial_password
      session.delete(:initial_password)
      redirect_to new_user_session_path, alert: "Password setup expired. Sign in again or request a password reset.", status: :see_other
    end

    def pending_user(scope)
      token = session.dig(:pending_login, "token")
      return unless token

      user = scope.find_by_token_for(:login_challenge, token)
      user if user&.otp_required_for_login? && user.active_for_authentication?
    end

    def expire_challenge
      session.delete(:pending_login)
      redirect_to new_user_session_path, alert: "Verification expired or unavailable. Please sign in again.", status: :see_other
    end

    def reject_password(reason = :invalid)
      self.resource = User.new(email: sign_in_params[:email])
      flash.now[:alert] = I18n.t(reason, scope: "devise.failure")
      render :new, status: :unprocessable_content
    end

    def finish_login(user, remember)
      session.delete(:pending_login)
      user.remember_me = remember
      PaperTrail.request(whodunnit: user.id.to_s) do
        user.after_database_authentication
        sign_in(:user, user)
      end
      set_flash_message!(:notice, :signed_in)
      redirect_to after_sign_in_path_for(user), status: :see_other
    end
end
