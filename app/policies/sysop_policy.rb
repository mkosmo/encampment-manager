class SysopPolicy < ApplicationPolicy
  def access?
    access.sysop? && user.otp_required_for_login?
  end
end
