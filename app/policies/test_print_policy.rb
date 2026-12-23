class TestPrintPolicy < ApplicationPolicy
  def show?
    eligible? && (managed.exists? || assigned.any? { |event| printable?(event) })
  end

  def events
    return Event.none unless eligible?

    ids = assigned.select { |event| printable?(event) }.map(&:id)
    managed.or(Event.where(id: ids))
  end

  private
    def eligible?
      user&.active_for_authentication? && user.person_id.present?
    end

    def managed
      @managed ||= access.events(:admin).or(Event.where(activity_director_id: user.person_id))
    end

    def assigned
      positions = StaffAssignment.where(person_id: user.person_id, access_approved: true)
      @assigned ||= Event.where(id: positions.select(:event_id)).where.not(id: managed.select(:id))
    end

    def printable?(event)
      @printable ||= {}
      @printable.fetch(event.id) { @printable[event.id] = EventAccess.new(event, user.person).allows?("print") }
    end
end
