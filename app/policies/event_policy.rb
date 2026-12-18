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

  def manage_staff?
    return false unless record.activity_director_id

    return @manage_staff if defined?(@manage_staff)

    @manage_staff = update? || (user&.active_for_authentication? && user.person_id == record.activity_director_id)
  end

  def managed_position_ids
    @managed_position_ids ||= access.managed_positions.where(event_id: record.id).pluck(:id)
  end

  def manage_reports?(position_id)
    manage_staff? || managed_position_ids.include?(position_id)
  end

  def staff_editor?
    manage_staff? || managed_position_ids.any?
  end

  def manage_owner?
    access.organizations(:admin).exists?(orgid: record.orgid_in_database)
  end

  def transfer?
    manage_owner? && access.organizations(:admin).exists?(orgid: record.orgid)
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.merge(access.events)
    end
  end
end
