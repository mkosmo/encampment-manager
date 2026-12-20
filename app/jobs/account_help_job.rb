class AccountHelpJob < ApplicationJob
  self.log_arguments = false

  def perform(kind, reference)
    user = User.find_by_token_for(:account_help, reference)
    return unless user

    case kind
    when "password" then user.send_reset_password_instructions
    when "confirmation" then user.resend_confirmation_instructions
    when "unlock" then user.resend_unlock_instructions
    end
  end
end
