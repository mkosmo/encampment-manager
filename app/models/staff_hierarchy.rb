class StaffHierarchy
  Row = Data.define(:position, :depth, :department, :organization) do
    def label
      [ position.person.staff_name, position.title, department, organization ].compact.join(" · ")
    end
  end

  def initialize(event)
    @paths = event.event_organizations.paths
    @reports = event.staff_assignments.includes(person: :capwatch_member)
      .group_by(&:manager_id)
    @reports.each_value { |reports| reports.sort_by! { |position| sort_key(position) } }
  end

  # Omit an entire branch when picking a new manager for its root.
  def rows(except: nil)
    result = []
    pending = [ [ nil, 0, nil ] ]
    until pending.empty?
      position, depth, department = pending.pop
      if position
        next if position.id == except

        department = position.department || department
        result << Row.new(position, depth, department, @paths[position.event_organization_id])
      end
      @reports.fetch(position&.id, []).reverse_each do |report|
        pending << [ report, depth + 1, department ]
      end
    end
    result
  end

  private
    def sort_key(position)
      person = position.person
      first, _, last = person.local_name.to_s.rpartition(" ")
      [
        (person.name_last.presence || last).strip.downcase,
        (person.name_first.presence || first).strip.downcase,
        person.rank.to_s.strip.downcase,
        person.capid.to_i,
        position.created_at, position.id
      ]
    end
end
