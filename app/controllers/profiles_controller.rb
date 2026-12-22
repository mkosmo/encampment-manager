class ProfilesController < ApplicationController
  before_action :no_store

  def show
    authorize :profile
    return unless current_person

    @contact = current_person.profile_contact || current_person.build_profile_contact
    load_primary
  end

  def update
    authorize :profile
    @contact = current_person.profile_contact || current_person.build_profile_contact
    @contact.assign_attributes(params.require(:profile_contact).permit(:email, :cell_phone))
    if @contact.save_or_clear
      redirect_to profile_path, notice: "Profile saved.", status: :see_other
    else
      load_primary
      render :show, status: :unprocessable_content
    end
  end

  private
    def load_primary
      @primary = StaffDirectory.primary_contacts([ current_person ])[current_person.capid]
    end
end
