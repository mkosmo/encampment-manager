module Accountability
  class Operations
    DESTINATIONS = {
      "drop_off" => "arrived", "sign_in" => "present",
      "leave" => "away", "return" => "present", "sign_out" => "departed", "no_show" => "absent"
    }.freeze

    def initialize(event, user)
      @event = event
      @user = user
    end

    # The controller holds the event lock for the entire operation, including check membership.
    def move!(person, fields)
      action = fields[:movement]
      raise ArgumentError, "That transition is no longer available." unless person.actions.include?(action)
      if action == "sign_in" && fields[:verified] != "1"
        raise ArgumentError, "Verify the attendee’s information before sign-in."
      end

      now = Time.current
      if action == "leave"
        minutes = Integer(fields[:minutes], exception: false)
        raise ArgumentError, "Enter a trip duration from 1 to 10,080 minutes." unless minutes&.between?(1, 10_080)
        due = now + minutes.minutes
      end
      location = action == "no_show" ? "Did not arrive" : fields[:location]
      location = "Drop-off" if action == "drop_off" && location.blank?
      location = "Destination not provided" if action == "sign_out" && location.blank?
      if %w[drop_off sign_in].include?(action) && %w[expected absent].include?(person.status)
        window = @event.current_arrival_window
        notes = []
        if window
          person.arrived_window = window
          notes << "Arrived during #{window.name}"
          if person.arrival_window_id != window.id
            notes << (person.arrival_window ? "Wrong window · expected #{person.arrival_window.name}" : "No assigned window")
          end
        end
        notes << [ "Expected late", person.late_note ].compact.join(" · ") if person.expected_late?
        person.assign_attributes(expected_late: false, late_note: nil)
        arrival_note = notes.join(" · ").presence
      elsif action == "no_show" && (window = @event.current_arrival_window) && person.arrival_window_id != window.id
        raise ArgumentError, "Not expected in this window."
      end
      movement = person.movements.create!(user: @user, action: action, location: location, arrival_note: arrival_note,
        responsible_party: fields[:responsible_party], return_due_at: due)
      person.status = DESTINATIONS.fetch(action) { person.status == "present" ? "present" : "arrived" }
      person.signed_in_at = now if action == "sign_in"
      person.signed_out_at = now if action == "sign_out"
      person.last_seen_at = now unless action == "no_show"
      person.update!(location: movement.location, return_due_at: due)
      reconcile!(person, action)
    end

    def finish_processing!(ids, revision)
      raise ArgumentError, "In-processing is not open." unless @event.in_processing?
      unless @event.arrival_revision == revision
        raise ArgumentError, "Arrivals changed. Review the list again before closing in-processing."
      end

      window = @event.current_arrival_window
      scope = window ? window.attendees : @event.attendees
      expected = scope.where(status: "expected", expected_late: false, id: ids).to_a
      raise ArgumentError, "Select only attendees who have not arrived." unless expected.size == ids.size

      expected.each { |person| move!(person, movement: "no_show") }
      window&.update!(closed_at: Time.current)
      @event.update!(accountability_phase: "active")
    end

    TRANSITIONS = {
      "active" => %w[in_processing out_processing],
      "out_processing" => %w[active closed],
      "closed" => %w[out_processing]
    }.freeze

    def transition!(from, to)
      unless @event.accountability_phase == from && TRANSITIONS.fetch(from, []).include?(to)
        raise ArgumentError, "This phase change is no longer available."
      end
      if to == "in_processing" && @event.arrival_windows.exists?
        raise ArgumentError, "Open a named arrival window instead."
      end
      if to == "closed" && current_check
        raise ArgumentError, "Close the open attendance check first."
      end

      @event.update!(accountability_phase: to)
    end

    def start_check!(name)
      raise ArgumentError, "Accountability is closed." if @event.accountability_closed?
      raise ArgumentError, "Close the current check first." if current_check
      members = @event.attendees.where(status: Attendee::ACTIVE + [ "away" ])
      raise ArgumentError, "No arrivals to check yet." unless members.exists?

      check = @event.attendance_checks.create!(name: name, user: @user)
      members.each do |person|
        check.entries.create!(attendee: person, status: person.status == "away" ? "away" : "pending")
      end
    end

    def confirm!(check_id, person, location)
      check = open_check!(check_id)
      entry = check.entries.find_by(attendee: person)
      unless entry&.status == "pending" && Attendee::ACTIVE.include?(person.status)
        raise ArgumentError, "This attendee is not awaiting confirmation."
      end

      movement = person.movements.create!(user: @user, action: "attendance", location: location)
      now = Time.current
      entry.update!(user: @user, status: "confirmed", confirmed_at: now)
      person.update!(last_seen_at: now, location: movement.location)
    end

    def close!(id)
      open_check!(id).update!(closed_at: Time.current)
    end

    private
      def current_check
        @event.attendance_checks.find_by(closed_at: nil)
      end

      def open_check!(id)
        check = current_check
        raise ArgumentError, "This attendance check has closed." unless check && check.id == id

        check
      end

      def reconcile!(person, action)
        check = current_check
        return unless check

        entry = check.entries.find_or_initialize_by(attendee: person)
        if %w[away departed].include?(person.status)
          entry.update!(status: person.status) unless entry.confirmed_at
        elsif Attendee::ACTIVE.include?(person.status) && (entry.new_record? || action == "return")
          entry.update!(status: "pending", confirmed_at: nil, user: nil)
        end
      end
  end
end
