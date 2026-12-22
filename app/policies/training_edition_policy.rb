class TrainingEditionPolicy < ApplicationPolicy
  def create? = access.global_admin?
end
