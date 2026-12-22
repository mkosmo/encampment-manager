class AccountabilityBaseController < ApplicationController
  before_action :load_event
  rescue_from ActiveRecord::RecordInvalid, ActiveRecord::StaleObjectError, ArgumentError, with: :operation_failed

  helper_method :permitted?, :event_wide?

  private
    def permissions
      @permissions ||= policy(@event).operations
    end

    def permitted?(key, attendee = nil)
      permissions.allows?(key, attendee&.person_id)
    end

    def event_wide?(key)
      permissions.person_ids(key).nil?
    end

    def require_permission!(key, attendee = nil)
      raise Pundit::NotAuthorizedError unless permitted?(key, attendee)
    end

    def access_rule = :accountability?

    def load_event
      response.headers["Cache-Control"] = "no-store"
      @event = authorize Event.friendly.find(params[:event_id]), access_rule
    end

    def change(permission = access_rule)
      @event.with_lock do
        # Re-evaluate after waiting for concurrent roster or grant edits.
        current = EventPolicy.new(current_user, @event)
        raise Pundit::NotAuthorizedError unless current.public_send(permission)

        @permissions = current.operations

        yield current
      end
      # Only broadcast an invalidation. Every dashboard refresh rechecks access.
      ActiveRecord.after_all_transactions_commit do
        Turbo::StreamsChannel.broadcast_update_to(@event, :accountability, target: "accountability-signal",
          html: '<span data-accountability-target="signal"></span>')
      rescue StandardError => error
        Rails.logger.warn("Accountability broadcast failed (#{error.class})")
      end
    end

    def roster
      @roster ||= Accountability::Roster.new(@event)
    end

    def operations
      Accountability::Operations.new(@event, current_user)
    end

    def dashboard
      event_accountability_path(@event)
    end

    def operation_failed(error)
      message = case error
      when ActiveRecord::RecordInvalid then error.record.errors.full_messages.to_sentence
      when ActiveRecord::StaleObjectError then "This attendee changed. Check the latest status before continuing."
      else error.message
      end
      redirect_to @attendee ? event_attendee_path(@event, @attendee) : dashboard, alert: message, status: :see_other
    end
end
