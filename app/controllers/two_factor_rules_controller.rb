class TwoFactorRulesController < ApplicationController
  def show
    authorize TwoFactorRules
    @required = TwoFactorRules.required
  end

  def update
    authorize TwoFactorRules
    selections = params.expect(required: []).reject(&:blank?)
    return head :bad_request unless (selections - TwoFactorRules::OPTIONS).empty?

    if current_user.verify_security_credentials(params[:current_password], params[:current_otp])
      TwoFactorRules.update!(selections)
      redirect_to two_factor_rules_path, notice: "Two-factor policy saved.", status: :see_other
    else
      redirect_to two_factor_rules_path, alert: "Check your password and code.", status: :see_other
    end
  end
end
