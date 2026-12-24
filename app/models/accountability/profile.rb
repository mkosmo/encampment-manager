module Accountability
  # A request-local view of a roster entry. Never save refreshed details over the snapshot.
  class Profile
    attr_reader :attendee, :student, :roles, :paths
    delegate :person, to: :attendee
    delegate :capid, to: :person

    def initialize(attendee, student, roles, paths, staff_size: nil, apparel: {}, privileged_rooms: false)
      @privileged_rooms = privileged_rooms
      @attendee = attendee
      @student = student
      @roles = roles
      @paths = paths
      @staff_size = staff_size
      @apparel = apparel
    end

    def name
      person.display_name || registration_name || attendee.name || "Member unavailable"
    end

    def home_unit
      member = person.capwatch_member
      return student.unit if student&.unit.present? && member&.unit.blank?

      [ member&.region, member&.wing, member&.unit ].compact_blank.join("-").presence || person.local_unit
    end

    def student?
      student.present?
    end

    def cadet?
      student? || person.capwatch_member&.record_type == "CADET" || person.rank.to_s.upcase.start_with?("C/") ||
        (person.display_name.blank? && attendee.cadet?)
    end

    STAFF_FILTERS = { "All staff" => "staff", "Cadet cadre" => "cadre", "Senior staff" => "senior" }.freeze

    def staff_groups
      return [] if roles.empty?

      groups = [ "staff" ]
      groups << "cadre" if cadet? && !student?
      groups << "senior" if !cadet? && capid.present?
      groups
    end

    def shirt_size
      return student.effective_shirt_size if student?

      @staff_size if roles.any?
    end

    def apparel_labels
      @apparel.transform_values do |excluded|
        excluded ? [ "NONE", ("(#{shirt_size})" if shirt_size) ].compact.join(" ") : shirt_size || "____"
      end
    end

    def bed
      return @bed if defined?(@bed)

      beds = attendee.event.dorm_beds
      beds = beds.joins(:dorm_room).where(dorm_rooms: { privileged: false }) unless @privileged_rooms
      @bed = beds.includes(dorm_room: :dorm_building).find_by(person_id: attendee.person_id)
    end

    def building_name = bed&.dorm_room&.dorm_building&.name
    def room_name = bed&.dorm_room&.name

    def roommates
      return [] unless bed

      @roommates ||= begin
        ids = bed.dorm_room.dorm_beds.where.not(person_id: attendee.person_id).pluck(:person_id)
        DormBed.occupant_names(attendee.event, ids, include_capid: false).values.sort
      end
    end

    def assignment
      titles = roles.map { |title, department| [ title, department ].compact.join(" · ") }
      titles << (student.eligible? ? "Student" : "Student (not slotted)") if student?
      titles.uniq.join(" / ").presence || "No current assignment"
    end

    def organization
      paths.join(" / ").presence
    end

    def warning
      return "Registration missing. Verify this attendee before proceeding." if attendee.student? && !student?
      return "Student is no longer slotted." if student? && !student.eligible?
      return "Staff assignment missing." if roles.empty? && !student?
      "Current member details unavailable. Showing roster name." if person.display_name.blank? && registration_name.blank?
    end

    def details
      { name: name, capid: capid, home_unit: home_unit, student: student?, cadet: cadet?,
        shirt_size: shirt_size, assignment: assignment, organization: organization }
    end

    def revision
      Digest::SHA256.hexdigest([ attendee.event.name, attendee.person_id, details, apparel_labels, warning,
        building_name, room_name, bed&.number, roommates, attendee.arrival_window_id,
        attendee.expected_late?, attendee.late_note, attendee.event.current_arrival_window&.id ].to_json)
    end

    private
      def registration_name
        [ student.grade, student.first_name, student.last_name ].compact.join(" ") if student?
      end
  end
end
