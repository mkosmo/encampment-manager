class EventPolicy < ApplicationPolicy
  # Signed-in users without grants see an empty dashboard.
  def index?
    user&.active_for_authentication?
  end

  def show?
    access.events.exists?(id: record.id)
  end

  def create?
    access.organizations(:admin).exists?(orgid: record.orgid)
  end

  def update?
    access.events(:admin).exists?(id: record.id)
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.merge(access.events)
    end
  end
end
