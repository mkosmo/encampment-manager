class StaffDirectory
  Entry = Data.define(:person, :assignments, :email, :cell_phone)

  def initialize(event)
    @event = event
  end

  def entries
    assignments = {}
    assignments[@event.activity_director] = [ "Activity director" ] if @event.activity_director
    StaffHierarchy.new(@event).rows.each do |row|
      roles = assignments[row.position.person] ||= []
      roles << [ row.position.title.presence || "Staff", row.department, row.organization ].compact.join(" · ")
    end

    overrides = @event.staff_contacts.index_by(&:person_id)
    contacts = primary_contacts(assignments.keys)
    assignments.sort_by { |person, _| person.staff_sort_key }.map do |person, roles|
      override = overrides[person.id]
      primary = contacts[person.capid]
      Entry.new(person, roles, override&.email || primary&.email, override&.cell_phone || primary&.cell_phone)
    end
  end

  def primary_contacts(people)
    members = people.select(&:capwatch_member).index_by(&:capid)
    CAPWATCH::MemberContact.where(capid: members.keys, do_not_contact: [ false, nil ])
      .where("upper(btrim(priority)) = 'PRIMARY' AND upper(btrim(record_type)) IN ('EMAIL', 'CELL PHONE')")
      .group_by(&:capid).transform_values do |rows|
        values = rows.group_by { |row| row.record_type.strip.upcase }.transform_values do |group|
          distinct = group.filter_map { |row| row.contact&.strip.presence }.uniq
          distinct.first if distinct.one?
        end
        contact = StaffContact.new(event: @event, person: members.fetch(rows.first.capid), email: values["EMAIL"], cell_phone: values["CELL PHONE"])
        contact.validate
        contact.email = nil if contact.errors[:email].any?
        contact.cell_phone = nil if contact.errors[:cell_phone].any?
        contact
      end
  end
end
