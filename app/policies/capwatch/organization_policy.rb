module CAPWATCH
  class OrganizationPolicy < ApplicationPolicy
    def show?
      access.organizations.exists?(orgid: record.orgid)
    end

    class Scope < ApplicationPolicy::Scope
      def resolve
        scope.merge(access.organizations)
      end
    end
  end
end
