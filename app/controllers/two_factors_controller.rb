class TwoFactorsController < ApplicationController
  skip_before_action :require_two_factor_setup
  before_action :no_store

  def show
    authorize :two_factor
    redirect_to two_factor_setup_pending? ? new_two_factor_path : user_security_path
  end

  def new
    authorize :two_factor
    setup = session[:otp_setup]
    unless valid_setup?(setup)
      setup = { "user_id" => current_user.id, "expires" => 10.minutes.from_now.to_i, "secret" => User.generate_otp_secret }
      session[:otp_setup] = setup
    end
    @secret = setup["secret"]
    uri = current_user.otp_provisioning_uri(current_user.email, issuer: "Encampment Manager", otp_secret: @secret)
    png = RQRCode::QRCode.new(uri).as_png(module_px_size: 5, border_modules: 4)
    @qr = "data:image/png;base64,#{Base64.strict_encode64(png.to_s)}"
  end

  def create
    authorize :two_factor
    setup = session[:otp_setup]
    if valid_setup?(setup)
      @codes = current_user.enroll_two_factor(secret: setup["secret"], code: params[:otp_attempt],
        password: params[:current_password], current_code: params[:current_otp])
    end

    if @codes
      session.delete(:otp_setup)
      bypass_sign_in current_user
      render :recovery_codes
    else
      redirect_to new_two_factor_path, status: :see_other,
        alert: "Check your password and codes. If setup expired, scan the new QR code."
    end
  end

  def destroy
    authorize :two_factor
    if current_user.disable_two_factor(password: params[:current_password], code: params[:current_otp])
      session.delete(:otp_setup)
      bypass_sign_in current_user
      redirect_to user_security_path, notice: "Two-factor authentication disabled.", status: :see_other
    else
      redirect_to user_security_path, alert: "Could not disable two-factor authentication.", status: :see_other
    end
  end

  private
    def valid_setup?(setup)
      setup && setup["user_id"] == current_user.id && setup["expires"] > Time.current.to_i
    end
end
