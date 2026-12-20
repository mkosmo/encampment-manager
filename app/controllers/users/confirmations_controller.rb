class Users::ConfirmationsController < Devise::ConfirmationsController
  include AccountHelpRequests

  def create
    request_account_help(:confirmation)
  end
end
