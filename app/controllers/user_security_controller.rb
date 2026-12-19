class UserSecurityController < ApplicationController
  before_action :no_store

  def show
    authorize :user_security
  end

  def edit
    authorize :user_security
  end

  def update
    authorize :user_security
    if current_user.change_password(current_password: params[:current_password], code: params[:current_otp],
        password: params[:password], confirmation: params[:password_confirmation])
      session.delete(:otp_setup)
      bypass_sign_in current_user
      redirect_to user_security_path, notice: "Password changed.", status: :see_other
    else
      render :edit, status: :unprocessable_content
    end
  end
end
