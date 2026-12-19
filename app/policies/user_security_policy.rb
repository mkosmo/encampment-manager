class UserSecurityPolicy < ApplicationPolicy
  def show?
    user&.active_for_authentication?
  end

  def update? = show?
end
