class SysopController < ApplicationController
  before_action :authorize_sysop

  private
    def authorize_sysop
      no_store
      authorize :sysop, :access?
      # Operational views are global and have no per-event Pundit scope.
      skip_policy_scope
    end
end
