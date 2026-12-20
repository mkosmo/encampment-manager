module AccountHelpRequests
  private
    def request_account_help(kind)
      email = params[:user][:email] if params[:user].is_a?(ActionController::Parameters)
      AccountHelp.request(kind, email) if email.is_a?(String) && email.present?
      redirect_to new_user_session_path, status: :see_other,
        notice: "If your account is eligible, check your email for instructions. Allow a few minutes for delivery."
    end
end
