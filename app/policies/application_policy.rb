class ApplicationPolicy
  attr_reader :user, :record, :access

  def initialize(user, record)
    @user = user
    @record = record
    @access = RoleAccess.new(user)
  end

  def index? = false
  def show? = false
  def create? = false
  def update? = false
  def destroy? = false
  def new? = create?
  def edit? = update?

  class Scope
    attr_reader :scope, :access

    def initialize(user, scope)
      @scope = scope
      @access = RoleAccess.new(user)
    end

    def resolve
      scope.none
    end
  end
end
