class ApplicationController < ActionController::Base
  include Pundit::Authorization

  before_action :authenticate_user!
  before_action :set_paper_trail_whodunnit
  before_action :require_two_factor_setup, unless: :devise_controller?
  after_action :verify_authorized, unless: :devise_controller?
  after_action :verify_policy_scoped, if: -> { !devise_controller? && action_name == "index" }

  rescue_from Pundit::NotAuthorizedError do
    head :forbidden
  end

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  helper_method :current_person, :two_factor_setup_pending?

  private
    def require_two_factor_setup
      redirect_to new_two_factor_path, status: :see_other if two_factor_setup_pending?
    end

    def two_factor_setup_pending?
      return @two_factor_setup_pending if defined?(@two_factor_setup_pending)

      @two_factor_setup_pending = current_user&.needs_two_factor_setup?
    end

    def current_person
      current_user&.person
    end
end
