module RegistrationZone
  class Refresh
    attr_reader :workbook, :added, :updated, :removed, :unassigned, :changes

    def initialize(event, workbook)
      @event = event
      @workbook = workbook
      if event.registration_zone_experience_id.present? && event.registration_zone_experience_id != workbook.experience_id
        raise Workbook::Invalid, "This report belongs to a different Registration Zone event."
      end

      current = event.students.includes(person: :capwatch_member).order(:id).to_a
      @revision = Digest::SHA256.hexdigest(current.map { |s| [ s.id, s.updated_at.iso8601(6) ] }.to_json)
      by_capid = current.index_by { |s| s.person.capid }
      registrations = current.index_by(&:registration_id)
      @changes = {}
      @added, @updated, @unassigned = [], [], []
      workbook.rows.each do |row|
        capid = row.fetch("RegistrantsCAPID").strip
        attrs = workbook.attributes(row)
        student = by_capid.delete(capid)
        previous = registrations[attrs[:registration_id]]
        if previous && previous != student
          raise Workbook::Invalid, "A registration ID changed owners. Check the CAPIDs before refreshing."
        end

        if student
          next if student.registration_digest == attrs[:registration_digest] &&
            student.slotted == attrs[:slotted] && student.shirt_size == attrs[:shirt_size]

          before = student.registration_fields
          # A different Excel column order alone is not a registration change.
          next if before == row && student.slotted == attrs[:slotted] && student.shirt_size == attrs[:shirt_size]

          @changes[student.id] = changes_for(student, before, row, attrs)
          student.assign_attributes(attrs)
          if !student.eligible? && student.event_organization_id
            @unassigned << student
            student.event_organization = nil
          end
          @updated << student
        else
          attrs[:shirt_size_override] = attrs[:shirt_size] if event.shirt_sizes_locked?
          @added << [ capid, attrs ]
        end
      end
      @removed = by_capid.values
    end

    # Keep uploaded files and unconfirmed student data out of storage and logs.
    def token(user)
      headers = workbook.rows.first.keys
      values = workbook.rows.map { |row| row.values_at(*headers) }
      self.class.encryptor.encrypt_and_sign([ @revision, headers, values ],
        purpose: "roster:#{@event.id}:#{user.id}", expires_in: 15.minutes)
    end

    def self.confirm!(event, user, token)
      event.with_lock do
        data = encryptor.decrypt_and_verify(token, purpose: "roster:#{event.id}:#{user.id}")
        raise Workbook::Invalid, "Preview expired. Upload the report again." unless data

        revision, headers, values = data
        refresh = new(event, Workbook.new(values.map { |row| headers.zip(row).to_h }))
        refresh.apply!(revision)
      end
    rescue ActiveSupport::MessageEncryptor::InvalidMessage
      raise Workbook::Invalid, "Invalid preview. Upload the report again."
    end

    def self.encryptor
      key = Rails.application.key_generator.generate_key("registration-zone-preview", 32)
      ActiveSupport::MessageEncryptor.new(key, cipher: "aes-256-gcm", serializer: JSON)
    end

    def apply!(revision)
      raise Workbook::Invalid, "Roster changed since preview. Upload the report again." unless @revision == revision

      @event.update!(registration_zone_experience_id: workbook.experience_id) unless @event.registration_zone_experience_id
      removed.each(&:destroy!)
      updated.each(&:save!)
      people = Person.where(capid: added.map(&:first)).index_by(&:capid)
      added.each do |capid, attrs|
        person = people[capid] || Person.create!(capid: capid)
        @event.students.create!(attrs.merge(person: person))
      end
      self
    end

    private
      # Only display values for roster fields. Other columns may contain sensitive free text.
      VISIBLE_FIELDS = %w[RegistrationStatus NameFirst NameLast Rank Region Wing Unit ShirtSize
                          Slotted SlottingPreferenceNumber SlotScore RegistrationID].freeze

      def changes_for(student, before, row, attrs)
        changes = (before.keys | row.keys).filter_map do |field|
          next if before.key?(field) == row.key?(field) && before[field] == row[field]

          label = field.underscore.humanize
          if VISIBLE_FIELDS.include?(field)
            [ label, before[field].presence || "Blank", row[field].presence || "Blank" ]
          else
            [ label ]
          end
        end
        if student.slotted != attrs[:slotted]
          states = { nil => "No slotting", true => "Slotted", false => "Not slotted" }
          changes << [ "Assignment eligibility", states.fetch(student.slotted), states.fetch(attrs[:slotted]) ]
        end
        if student.shirt_size != attrs[:shirt_size] && before["ShirtSize"] == row["ShirtSize"]
          changes << [ "Roster shirt size", student.shirt_size || "Blank", attrs[:shirt_size] || "Blank" ]
        end
        if attrs[:slotted] == false && student.event_organization_id
          @paths ||= @event.event_organizations.paths
          changes << [ "Assignment", @paths.fetch(student.event_organization_id), "Unassigned" ]
        end
        changes
      end
  end
end
