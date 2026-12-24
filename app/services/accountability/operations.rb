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
      exception_note = sign_in_exception_note(person, fields) if action == "sign_in" && person.sign_in_exception
      unless exception_note || (fields[:exception].nil? && person.actions.include?(action))
        raise ArgumentError, "That transition is no longer available."
      end
      if action == "sign_in"
        raise ArgumentError, "Verify the attendee’s information before sign-in." unless fields[:verified] == "1"

        # An unused approval must never carry over to a later visit.
        person.assign_attributes(sign_in_approved_by: nil, sign_in_approval_reason: nil, signed_out_at: nil)
      end

      if action == "sign_out"
        loans = @event.room_key_loans.where(person_id: person.person_id)
        if confirm_keys!(loans, fields[:keys_confirmation])
          exception_note = "Final sign-out authorized with outstanding room keys."
        end
      end

      now = Time.current
      if action == "leave"
        minutes = Integer(fields[:minutes], exception: false)
        raise ArgumentError, "Enter a trip duration from 1 to 10,080 minutes." unless minutes&.between?(1, 10_080)
        due = now + minutes.minutes
      end
      location = action == "no_show" ? "No show" : fields[:location]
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
      elsif action == "no_show"
        arrival_note = [ "Expected late", person.late_note ].compact.join(" · ") if person.expected_late?
        person.assign_attributes(expected_late: false, late_note: nil, arrived_window: nil)
      end
      arrival_note = "Meal · #{fields[:meal_name]}" if action == "relocate" && fields[:meal_name].present?
      arrival_note = [ exception_note, arrival_note ].compact.join(" · ").presence
      history_action = action == "relocate" && fields[:location_scan] ? "location_scan" : action
      movement = person.movements.create!(user: @user, action: history_action, location: location, arrival_note: arrival_note,
        responsible_party: fields[:responsible_party], return_due_at: due)
      reentry = person.status == "departed" && action == "sign_in"
      person.status = DESTINATIONS.fetch(action) { person.status == "present" ? "present" : "arrived" }
      person.signed_in_at = now if action == "sign_in"
      person.signed_out_at = now if action == "sign_out"
      person.last_seen_at = now unless action == "no_show"
      person.update!(location: movement.location, return_due_at: due)
      reconcile!(person, reentry || action == "return")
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

    def transition!(from, to, keys_confirmation: nil)
      unless @event.accountability_phase == from && TRANSITIONS.fetch(from, []).include?(to)
        raise ArgumentError, "This phase change is no longer available."
      end
      if to == "in_processing" && @event.arrival_windows.exists?
        raise ArgumentError, "Open a named arrival window instead."
      end
      if to == "closed" && current_check
        raise ArgumentError, "Close the open attendance check first."
      end

      confirm_keys!(@event.room_key_loans, keys_confirmation) if to == "closed"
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

      record_presence!(person, location, entry)
    end

    def mark_present!(person, location)
      unless person.status == "present" && person.actions.include?("relocate")
        raise ArgumentError, "Attendance requires a signed-in attendee on site."
      end

      record_presence!(person, location)
    end

    def close!(id)
      open_check!(id).update!(closed_at: Time.current)
    end

    private
      def confirm_keys!(loans, confirmation)
        revision = loans.outstanding_revision
        return false unless revision
        unless revision == confirmation
          raise ArgumentError, "Room keys are still checked out. Review the outstanding keys and confirm before proceeding."
        end

        true
      end

      def record_presence!(person, location, entry = nil)
        movement = person.movements.create!(user: @user, action: "attendance", location: location)
        entry&.update!(user: @user, status: "confirmed", confirmed_at: movement.created_at)
        person.update!(last_seen_at: movement.created_at, location: movement.location)
      end

      def sign_in_exception_note(person, fields)
        case fields[:exception]
        when "approved"
          approver = person.sign_in_approved_by
          raise ArgumentError, "A one-time approval is required." unless approver

          "#{person.sign_in_exception} · Approved by #{approver.person&.staff_name || approver.id} · #{person.sign_in_approval_reason}"
        when "override"
          reason = fields[:reason].to_s.strip
          raise ArgumentError, "Enter an override reason of up to 150 characters." unless reason.length.between?(1, 150)

          "#{person.sign_in_exception} · Override · #{reason}"
        end
      end

      def current_check
        @event.attendance_checks.find_by(closed_at: nil)
      end

      def open_check!(id)
        check = current_check
        raise ArgumentError, "This attendance check has closed." unless check && check.id == id

        check
      end

      def reconcile!(person, returning)
        check = current_check
        return unless check

        entry = check.entries.find_or_initialize_by(attendee: person)
        if person.status == "absent"
          entry.update!(status: "absent") if entry.persisted? && !entry.confirmed_at
        elsif %w[away departed].include?(person.status)
          entry.update!(status: person.status) unless entry.confirmed_at
        elsif Attendee::ACTIVE.include?(person.status) && (entry.new_record? || returning || entry.status == "absent")
          entry.update!(status: "pending", confirmed_at: nil, user: nil)
        end
      end
  end
end
