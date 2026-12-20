class SysopController < ApplicationController
  before_action :authorize_sysop

  private
    def authorize_sysop
      no_store
      authorize :sysop, :access?
      # The queue backend is global and has no per-event Pundit scope.
      skip_policy_scope
    end
end
