module Accountability
  class Roster
    def initialize(event, privileged_rooms: false)
      @privileged_rooms = privileged_rooms
      @event = event
    end

    def additions
      ids = [ @event.activity_director_id ] + @event.staff_assignments.pluck(:person_id) +
        @event.students.where(slotted: [ true, nil ]).pluck(:person_id)
      people = Person.where(id: ids.compact.uniq - @event.attendees.pluck(:person_id)).includes(:capwatch_member)
      attendees = people.map { |person| Attendee.new(event: @event, person: person) }
      profiles(attendees).values.map do |profile|
        profile.attendee.tap { |attendee| attendee.assign_attributes(profile.details) }
      end
    end

    def profile(attendee)
      profiles([ attendee ]).fetch(attendee.person_id)
    end

    # Load assignments in batches for the dashboard. Keep the whole management chain
    # available for inherited departments even when printing only one attendee.
    def profiles(attendees)
      return {} if attendees.empty?

      paths = @event.event_organizations.paths
      positions = @event.staff_assignments.order(:created_at, :id).index_by(&:id)
      by_person = positions.values.group_by(&:person_id)
      person_ids = attendees.map(&:person_id)
      exclusions = @event.apparel_exclusions.where(person_id: person_ids).by_person
      plan = ApparelPlan.new(@event) if exclusions.any?
      staff_sizes = @event.staff_shirt_sizes.where(person_id: person_ids).pluck(:person_id, :size).to_h
      students = @event.students.where(person_id: person_ids)
        .select(:id, :event_id, :person_id, :first_name, :last_name, :grade, :unit, :shirt_size, :shirt_size_override,
          :slotted, :event_organization_id).index_by(&:person_id)

      attendees.to_h do |attendee|
        id = attendee.person_id
        student = students[id]
        units = [ paths[student&.event_organization_id] ]
        roles = []
        roles << [ "Activity director", nil ] if id == @event.activity_director_id
        by_person.fetch(id, []).each do |position|
          units << paths[position.event_organization_id]
          manager = position
          manager = positions[manager.manager_id] while manager && !manager.department
          roles << [ position.title.presence || "Staff", manager&.department ]
        end
        apparel = {}
        if exclusions[id] && (student || roles.any?)
          plan.items_for(id, student: student.present?).each do |item|
            skipped = exclusions[id].include?(item["key"])
            name = !skipped && item["quantity"] > 1 ? "#{item["quantity"]} × #{item["name"]}" : item["name"]
            apparel[name] = skipped
          end
          apparel.clear unless apparel.value?(true)
        end
        [ id, Profile.new(attendee, student, roles, units.compact_blank.uniq, staff_size: staff_sizes[id], apparel: apparel,
          privileged_rooms: @privileged_rooms) ]
      end
    end

    def freeze!
      raise ArgumentError, "Roster already created." if @event.roster_frozen_at
      raise ArgumentError, "Assign an activity director first." unless @event.activity_director

      additions.each(&:save!)
      @event.update!(roster_frozen_at: Time.current)
    end

    def add!(person_id)
      raise ArgumentError, "Accountability is closed." if @event.accountability_closed?
      raise ArgumentError, "Create the roster first." unless @event.roster_frozen_at

      attendee = additions.find { |a| a.person_id == person_id }
      raise ArgumentError, "Choose a new staff member or eligible student." unless attendee

      attendee.save!
    end
  end
end
