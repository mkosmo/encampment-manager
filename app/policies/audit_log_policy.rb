class AuditLogPolicy < ApplicationPolicy
  def show? = access.administrator?

  class Scope < ApplicationPolicy::Scope
    # Follow PaperTrail's historical associations, including destroyed parents.
    def for_events(events)
      ids = events.select(:id)
      links = PaperTrail::VersionAssociation.where(foreign_type: "Event", foreign_key_id: ids)
      direct = links.where(foreign_key_name: "event_id").select(:version_id)
      rich_text = links.where(foreign_key_name: "record_id").select(:version_id)
      nested = AuditLog.parent_links(PaperTrail::VersionAssociation.all).where(parents: { id: direct }).select(:version_id)

      scope.where(item_type: "Event", item_id: events.select("events.id::text"))
        .or(scope.where(id: direct))
        .or(scope.where(item_type: "ActionText::RichText", id: rich_text))
        .or(scope.where(item_type: %w[AttendeeMovement AttendanceEntry MealEntry DormRoom EventPermissionSetEntry EventPermissionGroupMembership], id: nested))
    end

    def resolve
      return scope.none unless access.administrator?
      return scope.all if access.global_admin?

      people = AccountPolicy::Scope.new(user, Person.all).resolve
      identities = PaperTrail::VersionAssociation.where(foreign_key_name: "person_id", foreign_type: "Person",
        foreign_key_id: people.select(:id)).select(:version_id)
      for_events(access.events(:admin))
        .or(scope.where(item_type: "RoleAssignment", audit_orgid: access.organizations(:admin).select(:orgid)))
        .or(scope.where(item_type: "Person", item_id: people.select("people.id::text")))
        .or(scope.where(item_type: %w[User AccountInvitation FederationMapping ProfileContact], id: identities))
    end
  end
end
