class Users::UnlocksController < Devise::UnlocksController
  include AccountHelpRequests

  def create
    request_account_help(:unlock)
  end
end
