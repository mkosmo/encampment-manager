class ActivationsController < ApplicationController
  skip_before_action :authenticate_user!, :require_two_factor_setup
  before_action :load_invitation

  def show
  end

  def create
    @invitation.accept!(@token, params.expect(:password), params.expect(:password_confirmation))
    redirect_to new_user_session_path, notice: "Account activated. Please sign in.", status: :see_other
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
    flash.now[:alert] = "Check your password and confirmation or request another invitation."
    render :show, status: :unprocessable_content
  end

  private
    def load_invitation
      skip_authorization
      response.headers["Cache-Control"] = "no-store"
      response.headers["Referrer-Policy"] = "strict-origin"
      @token = params.expect(:token)
      @invitation = AccountInvitation.find_by_token_for(:activation, @token)
      if user_signed_in? || !@invitation&.available?
        redirect_to root_path, alert: "Sign out first or request a fresh invitation.", status: :see_other
      end
    end
end
