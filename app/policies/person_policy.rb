class PersonPolicy < ApplicationPolicy
  def index?
    access.global_admin? || access.events(:admin).exists? ||
      (user&.active_for_authentication? && user.person_id.present? &&
        Event.exists?(activity_director_id: user.person_id))
  end

  def create? = index?

  def update?
    index? && !record.on_roster? && (access.global_admin? || record.local_created_by_id == user.id)
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none unless user&.active_for_authentication? && user.person_id.present?

      local = scope.where.not(local_name: nil)
      return local if access.global_admin?

      events = access.events(:admin).or(Event.where(activity_director_id: user.person_id))
      local.where(local_created_by_id: user.id)
        .or(local.where(id: events.select(:activity_director_id)))
        .or(local.where(id: StaffAssignment.where(event_id: events.select(:id)).select(:person_id)))
    end
  end
end
