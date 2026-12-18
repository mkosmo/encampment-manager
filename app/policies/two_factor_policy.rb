class TwoFactorPolicy < ApplicationPolicy
  def show?
    user&.active_for_authentication?
  end

  def create?
    show?
  end

  def destroy?
    show? && user.otp_required_for_login? && !user.two_factor_required?
  end
end
