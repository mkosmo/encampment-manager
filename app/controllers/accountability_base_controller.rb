class AccountabilityBaseController < ApplicationController
  before_action :load_event
  rescue_from ActiveRecord::RecordInvalid, ActiveRecord::StaleObjectError, ArgumentError, with: :operation_failed

  private
    def load_event
      response.headers["Cache-Control"] = "no-store"
      @event = authorize Event.find(params[:event_id]), :accountability?
    end

    def change(permission = :accountability?)
      @event.with_lock do
        authorize @event, permission
        yield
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
