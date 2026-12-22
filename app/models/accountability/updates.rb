module Accountability
  class Updates
    def self.publish(event, attendees: nil)
      ActiveRecord.after_all_transactions_commit { broadcast(event, attendees: attendees) }
    end

    # No personal data on Cable. Each client reloads through its authorized scope.
    def self.broadcast(event, attendees: nil)
      signal(event, :accountability)
      return signal(event, :unit_structure) unless attendees

      people = attendees.map(&:person_id).uniq
      units = event.students.where(person_id: people, slotted: [ true, nil ]).pluck(:event_organization_id)
      units.concat(event.staff_assignments.where(person_id: people).pluck(:event_organization_id))
      parents = event.event_organizations.pluck(:id, :parent_id).to_h
      sent = Set.new
      units.each do |id|
        while id && sent.add?(id)
          signal(event, :unit_updates, id)
          id = parents[id]
        end
      end
    rescue StandardError => error
      Rails.logger.warn("Accountability routing failed (#{error.class})")
    end

    def self.signal(*stream)
      Turbo::StreamsChannel.broadcast_update_to(*stream, target: "accountability-signal",
        html: '<span data-accountability-target="signal"></span>')
    rescue StandardError => error
      Rails.logger.warn("Accountability broadcast failed (#{error.class})")
    end
    private_class_method :signal
  end
end
