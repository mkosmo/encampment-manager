class Users::PasswordsController < Devise::PasswordsController
  include AccountHelpRequests

  def create
    request_account_help(:password)
  end
end
