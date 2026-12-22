require "csv"

class Reports::Shirts
  Row = Data.define(:name, :capid, :size, :group, :kit, :sort_key, :no_show)
  Item = Data.define(:name, :quantity, :missing_color)

  attr_reader :rows, :units

  def initialize(event, units:)
    @event, @units = event, units
    @plan = ApparelPlan.new(event)
    @excluded = event.apparel_exclusions.by_person
    @absent = event.attendees.where(status: "absent").pluck(:person_id).to_set
    @people = {}
    add_students
    add_staff
    @rows = @people.values.reject { |row| row.kit.empty? }.sort_by(&:sort_key)
  end

  def sheets(alphabetical:)
    return { "All recipients" => rows } if alphabetical && rows.any?

    rows.group_by(&:group).sort_by { |label, _| label.downcase }.to_h
  end

  def summary(list = rows)
    counts = Hash.new { |hash, name| hash[name] = Hash.new(0) }
    list.each do |row|
      next unless row.size

      row.kit.each do |item|
        counts[item.name][row.size] += item.quantity unless item.missing_color
      end
    end
    counts.sort_by { |name, _| name.downcase }
  end

  def csv
    CSV.generate do |file|
      file << [ "Item", *Student::SHIRT_SIZES, "Total" ]
      summary.each do |name, counts|
        file << [ name, *counts.values_at(*Student::SHIRT_SIZES), counts.values.sum ]
      end
    end
  end

  private
    def kit(category, flight, person_id)
      @plan.items.filter_map do |item|
        next if @excluded[person_id]&.include?(item["key"])
        quantity = item.fetch(category)
        next if quantity.zero?

        colored = item["by_color"] == "1"
        color = @plan.colors[flight] if colored
        label = colored ? "#{item["name"]} · #{color || "Missing color"}" : item["name"]
        Item.new(label, quantity, colored && color.nil?)
      end
    end

    def add_students
      paths = @event.event_organizations.paths
      eligible = @event.students.where(slotted: [ true, nil ])
      eligible = eligible.where(event_organization_id: units.to_a) if units
      eligible.includes(person: :capwatch_member).each do |student|
        group = paths[student.event_organization_id] || "Unassigned"
        add(student.person, student.display_name, student.effective_shirt_size, group,
          kit("students", student.event_organization_id, student.person_id), student.last_name, student.first_name)
      end
    end

    def add_staff
      sizes = @event.staff_shirt_sizes.pluck(:person_id, :size).to_h
      StaffHierarchy.new(@event).rows.each do |row|
        next if units && !units.include?(row.position.event_organization_id)

        person = row.position.person
        add_staff_member(person, sizes, row.department || "Unassigned")
      end
      director = @event.activity_director
      add_staff_member(director, sizes, "Activity director") if director && !units
    end

    def add_staff_member(person, sizes, department)
      flight = @plan.assignments[person.id]
      group = flight ? (@plan.flights[flight] || "Unassigned flight") : "Staff · #{department}"
      add(person, person.staff_name, sizes[person.id], group, kit(flight ? "flight_staff" : "staff", flight, person.id))
    end

    def add(person, name, size, group, items, last = nil, first = nil)
      local_first, _, local_last = person.local_name.to_s.rpartition(" ")
      key = [ person.name_last.presence || last || local_last, person.name_first.presence || first || local_first ].map(&:downcase)
      @people[person.id] ||= Row.new(name, person.capid, size, group, items, key + [ person.id ],
        @absent.include?(person.id))
    end
end
