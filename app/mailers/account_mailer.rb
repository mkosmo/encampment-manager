class AccountMailer < ApplicationMailer
  def invitation(invitation)
    @url = activation_url(token: invitation.generate_token_for(:activation))
    mail(to: invitation.email, from: Devise.mailer_sender, subject: "Activate your Encampment Manager account")
  end
end
