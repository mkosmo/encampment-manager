module Accountability
  class UnitRoster
    attr_reader :choices, :members, :attendees, :paths

    def initialize(event, policy, selected)
      children = event.event_organizations.pluck(:parent_id, :id).group_by(&:first)
      visible = descendants(children, policy.my_unit_roots).to_set
      @attendance_units = descendants(children, policy.attendance_roots).to_set
      @choices = event.event_organizations.paths.select { |id, _| visible.include?(id) }
      raise Pundit::NotAuthorizedError if selected.present? && !choices.key?(selected)

      units = selected.present? ? descendants(children, [ selected ]) : choices.keys
      students = event.students.where(event_organization_id: units, slotted: [ true, nil ])
      positions = event.staff_assignments.where(event_organization_id: units)
      @members = (students.to_a + positions.to_a).group_by(&:person_id)
      @paths = choices.slice(*units)
      @attendees = event.attendees.where(person_id: members.keys).index_by(&:person_id)
    end

    def can_mark?(person_id)
      members.fetch(person_id, []).any? { |assignment| @attendance_units.include?(assignment.event_organization_id) }
    end

    def rows
      people = Person.where(id: members.keys).includes(:capwatch_member).index_by(&:id)
      members.map do |id, assignments|
        person = people.fetch(id)
        name = person.display_name || assignments.find { |a| a.is_a?(Student) }&.display_name || "Member unavailable"
        roles = assignments.map do |assignment|
          role = assignment.is_a?(Student) ? "Student" : assignment.title.presence || "Staff"
          "#{paths.fetch(assignment.event_organization_id)} · #{role}"
        end
        [ person, name, roles.uniq.sort, attendees[id] ]
      end.sort_by do |person, name, roles, attendee|
        [ attendee&.status == "absent" ? 1 : 0, roles.first.split(" · ").first, person.staff_sort_key, name ]
      end
    end

    private
      def descendants(children, roots)
        ids = Set.new
        pending = roots.dup
        until pending.empty?
          id = pending.pop
          next unless ids.add?(id)

          children.fetch(id, []).each { |_, child| pending << child }
        end
        ids.to_a
      end
  end
end
