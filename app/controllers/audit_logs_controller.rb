class AuditLogsController < ApplicationController
  def show
    no_store
    history = AuditLogPolicy::Scope.new(current_user, PaperTrail::Version.all)
    if request.path_parameters[:event_id]
      @event = authorize Event.friendly.find(request.path_parameters[:event_id]), :audit_log?
      versions = history.for_events(Event.where(id: @event.id))
    else
      authorize :audit_log
      @events = RoleAccess.new(current_user).events(:admin).order(:name).pluck(:name, :id)
      versions = if params[:camp].present?
        raise Pundit::NotAuthorizedError unless @events.any? { |_, id| id == params[:camp] }

        history.for_events(Event.where(id: params[:camp]))
      else
        history.resolve
      end
    end
    @path = @event ? event_audit_log_path(@event) : audit_log_path
    @filters = params.permit(:kind, :operation, :actor, :record_id, :from, :through, :sort, :limit).to_h
    @filters[:camp] = params[:camp] if !@event && params[:camp].present?
    @log = AuditLog.new(versions, @filters, params[:page], viewer: current_user)
    @event_names = @events.to_h { |name, id| [ id, name ] } unless @event
  end
end
