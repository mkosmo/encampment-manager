class PagesController < ApplicationController
  skip_before_action :authenticate_user!, only: %i[privacy terms]

  def privacy
    skip_authorization
  end

  def terms
    skip_authorization
  end
end
