class EventPolicy < ApplicationPolicy
  # Signed-in users without grants see an empty dashboard.
  def index?
    user&.active_for_authentication?
  end

  def show?
    access.events.exists?(id: record.id)
  end

  def new?
    access.organizations(:admin).exists?
  end

  def create?
    access.organizations(:admin).exists?(orgid: record.orgid)
  end

  def update?
    access.events(:admin).exists?(id: record.id)
  end

  def manage_staff?
    record.activity_director_id.present? && manage_roster?
  end

  def manage_roster?
    return @manage_roster if defined?(@manage_roster)

    @manage_roster = update? || (user&.active_for_authentication? && user.person_id.present? &&
      user.person_id == record.activity_director_id)
  end

  def accountability?
    manage_roster? || (user&.active_for_authentication? && user.person_id.present? &&
      record.staff_assignments.exists?(person_id: user.person_id))
  end

  def logistics?
    accountability?
  end

  def view_roster?
    manage_roster? || roster_organization_ids.any?
  end

  def visible_students
    return record.students if manage_roster?

    record.students.where(event_organization_id: roster_organization_ids)
  end

  def roster_organization_ids
    return [] unless user&.active_for_authentication? && user.person_id.present?

    @roster_organization_ids ||= begin
      ids = record.staff_assignments.where(person_id: user.person_id).where.not(event_organization_id: nil)
        .pluck(:event_organization_id)
      children = record.event_organizations.pluck(:parent_id, :id).group_by(&:first)
      visible = Set.new
      until ids.empty?
        id = ids.pop
        next unless visible.add?(id)

        children.fetch(id, []).each { |_, child| ids << child }
      end
      visible.to_a
    end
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
