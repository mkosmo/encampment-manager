class RoleAssignmentsController < ApplicationController
  def index
    authorize RoleAssignment
    access = policy(RoleAssignment).access
    @targets = []
    @targets << [ "Global", "global" ] if access.global_admin?
    access.organizations(:admin).order(:name).each do |org|
      @targets << [ "Organization · #{org.name} (#{org.orgid})", "organization:#{org.orgid}" ]
    end
    access.events(:admin).order(:name).each do |event|
      @targets << [ "Event · #{event.name} (ORGID #{event.orgid}, #{event.id.first(8)})", "event:#{event.id}" ]
    end
    @assignments = policy_scope(RoleAssignment).includes(:event, :organization, person: :capwatch_member)
      .order(created_at: :desc)
  end

  def create
    fields = params.expect(role_assignment: [ :role, :target, :identifier ])
    kind, key = fields[:target].to_s.split(":", 2)
    assignment = RoleAssignment.new(scope_type: kind, role: fields[:role])
    assignment.orgid = key if kind == "organization"
    assignment.event_id = key if kind == "event"
    authorize assignment

    identifier = fields[:identifier].to_s.strip
    assignment.person = if identifier.match?(/\A[0-9]+\z/)
      Person.find_by(capid: identifier)
    else
      Person.find_by(id: identifier)
    end

    if assignment.save
      redirect_to role_assignments_path, notice: "Role assigned.", status: :see_other
    else
      redirect_to role_assignments_path, alert: assignment.errors.full_messages.to_sentence, status: :see_other
    end
  end

  def destroy
    assignment = policy_scope(RoleAssignment).find(params[:id])
    authorize assignment
    assignment.destroy!
    redirect_to role_assignments_path, notice: "Role revoked.", status: :see_other
  end
end
