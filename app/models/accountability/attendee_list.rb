module Accountability
  class AttendeeList
    LIMITS = [ 10, 25, 50, 100 ].freeze
    STATUS_FILTERS = {
      "" => "All",
      **Attendee::STATUSES.slice("expected", "arrived", "present"),
      "unsigned" => "Not Yet Signed In",
      **Attendee::STATUSES.slice("away", "departed", "absent"),
      "late" => "Expected Late"
    }.freeze
    SORTS = {
      "Last name" => "name", "CAPID" => "capid", "Organization" => "organization",
      "Assignment" => "assignment", "Status" => "status", "Location" => "location",
      "Last seen" => "seen", "Return due" => "due"
    }.freeze
    attr_reader :pagy, :people, :sort, :direction, :query, :group, :status

    def initialize(people, profiles, entries, params)
      @entries = entries
      @query = params[:attendee_search].to_s.strip
      @terms = @query.downcase.split
      @group = params[:group].presence_in(%w[cadet student] + Profile::STAFF_FILTERS.values)
      @status = params[:status].presence&.presence_in(STATUS_FILTERS.keys + %w[pending])
      @sort = params[:sort].presence_in(SORTS.values) || "name"
      @direction = params[:direction] == "desc" ? "desc" : "asc"
      limit = params[:limit].to_s.to_i.presence_in(LIMITS) || 25
      matches = people.select { |person| matches?(person, profiles.fetch(person.person_id)) }
      matches.sort_by! { |person| sort_key(person, profiles.fetch(person.person_id)) }
      matches.reverse! if direction == "desc"

      @pagy = Pagy::Offset.new(count: matches.size, limit: limit, page: [ params[:page].to_s.to_i, 1 ].max)
      @pagy = Pagy::Offset.new(count: matches.size, limit: limit, page: @pagy.last) unless @pagy.in_range?
      @people = matches.slice(@pagy.offset, @pagy.limit)
    end

    private
      def matches?(person, profile)
        return false if group == "cadet" && !profile.cadet?
        return false if group == "student" && !(profile.student? || person.student?)
        return false if Profile::STAFF_FILTERS.value?(group) && !profile.staff_groups.include?(group)

        entry = @entries[person.id]
        case status
        when "late" then return false unless person.expected_late?
        when "unsigned" then return false unless person.not_signed_in_yet?
        when "pending" then return false unless entry&.status == "pending"
        else return false if status && status != person.report_status
        end
        return true if @terms.empty?

        text = [ profile.name, profile.capid, profile.organization, profile.assignment, profile.home_unit,
          person.arrival_window&.name, person.late_note, profile.warning, ("Cadet" if profile.cadet?), person.location, person.status_label,
          ("Overdue" if person.overdue?),
          entry&.status == "pending" ? "Unconfirmed" : entry&.status ].compact.join(" ").downcase
        @terms.all? { |term| text.include?(term) }
      end

      def sort_key(person, profile)
        member = person.person
        last = member.name_last.presence || profile.student&.last_name || member.local_name.to_s.split.last || profile.name
        first = member.name_first.presence || profile.student&.first_name || profile.name
        value = case sort
        when "capid" then profile.capid&.to_i
        when "organization" then profile.organization&.downcase
        when "assignment" then profile.assignment.downcase
        when "status" then person.status_label
        when "location" then person.location&.downcase
        when "seen" then person.last_seen_at
        when "due" then person.return_due_at
        end
        # Keep missing values last in either direction and break ties consistently.
        missing = value.nil? == (direction == "asc") ? 1 : 0
        [ missing, value, last.downcase, first.downcase, profile.capid.to_i, person.id ]
      end
  end
end
