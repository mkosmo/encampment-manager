class Reports::StaffContactsController < Reports::BaseController
  before_action :load_contact

  def edit
  end

  def update
    @contact.assign_attributes(params.require(:staff_contact).permit(:email, :cell_phone))
    unless @contact.save_or_clear
      return render :edit, status: :unprocessable_entity
    end
    redirect_to event_reports_staff_directory_path(@event, anchor: helpers.dom_id(@person)), notice: "Directory contact saved.", status: :see_other
  end

  private
    def load_contact
      authorize @event, :show?
      staff = Person.where(id: @event.staff_assignments.select(:person_id))
      @person = staff.or(Person.where(id: @event.activity_director_id)).find(params[:person_id])
      raise Pundit::NotAuthorizedError unless policy(@event).edit_staff_contact?(@person)

      @contact = @event.staff_contacts.find_or_initialize_by(person: @person)
      @default = StaffDirectory.defaults([ @person ]).fetch(@person.id)
    end
end
