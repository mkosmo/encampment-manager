class TwoFactorRulesPolicy < ApplicationPolicy
  def show?
    access.global_admin? && user.otp_required_for_login?
  end

  def update?
    show?
  end
end
