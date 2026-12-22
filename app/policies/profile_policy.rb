class ProfilePolicy < ApplicationPolicy
  def show? = user&.active_for_authentication?
  def update? = show? && user.person_id.present?
end
