class LogisticsController < ApplicationController
  before_action :load_event
  rescue_from ActiveRecord::RecordInvalid, ArgumentError, with: :operation_failed

  def show
    @search = params[:person_search].to_s.strip
    @people = search_people if @search.present?
    @outstanding = @event.equipment_issues.where(returnable: true, returned_at: nil)
      .includes(person: :capwatch_member).order(:created_at)
    @outstanding = @outstanding.where(person_id: equipment_people.select(:id))
    if params[:person_id].present? || params[:attendee_id].present?
      load_person(equipment_people)
      @issues = @event.equipment_issues.where(person: @person).order(:created_at, :id)
    end
    ids = [ @person&.id, *@people.to_a.map(&:id), *@outstanding.map(&:person_id) ].compact
    @students = @event.students.where(person_id: ids).select(:person_id, :first_name, :last_name, :grade).index_by(&:person_id)
  end

  def issue
    update_equipment do
      attributes = params.expect(equipment_issue: %i[item quantity returnable])
      @event.equipment_issues.create!(attributes.merge(person: @person, user: current_user))
    end
  end

  def receive
    update_equipment do
      issue = @event.equipment_issues.where(person: @person).find(params[:issue_id])
      raise ArgumentError, "No return due on that item." unless issue.outstanding?

      issue.update!(returned_at: Time.current, returned_by: current_user)
    end
  end

  private
    def load_event
      response.headers["Cache-Control"] = "no-store"
      @event = authorize Event.friendly.find(params[:event_id]), :logistics?
    end

    def equipment_people(operations = policy(@event).operations, key = "equipment")
      return Person.none unless EventPermissionGrant::EQUIPMENT.include?(key)

      ids = operations.person_ids(key)
      return Person.where(id: ids) if ids

      operations.allows?("equipment_directory") ? Person.all : Person.none
    end

    def load_person(scope)
      if params[:attendee_id].present?
        @attendee = @event.attendees.find_by(id: params.expect(:attendee_id))
        raise Pundit::NotAuthorizedError unless @attendee
      end
      @person = scope.find_by(id: @attendee&.person_id || params.expect(:person_id))
      raise Pundit::NotAuthorizedError unless @person
    end

    def search_people
      scope = equipment_people
      @search.first(150).split.first(10).each do |term|
        pattern = "%#{Person.sanitize_sql_like(term)}%"
        members = CAPWATCH::Member.where("name_first ILIKE ? OR name_last ILIKE ?", pattern, pattern)
        students = @event.students.where("first_name ILIKE ? OR last_name ILIKE ?", pattern, pattern)
        matches = Person.where("people.capid ILIKE ? OR people.local_name ILIKE ? OR people.id::text = ?", pattern, pattern, term)
          .or(Person.where(capid: members.select(:capid))).or(Person.where(id: students.select(:person_id)))
        scope = scope.and(matches)
      end
      scope.includes(:capwatch_member).order(:capid, :local_name, :id).limit(51).to_a
    end

    def person_label(person)
      student = @students[person.id]
      name = person.display_name || (student && [ student.grade, student.first_name, student.last_name ].compact.join(" "))
      [ name || "Member unavailable", person.capid ? "CAPID #{person.capid}" : person.id ].join(" · ")
    end
    helper_method :person_label

    def update_equipment
      @event.with_lock do
        operations = EventPolicy.new(current_user, @event).operations
        load_person(equipment_people(operations, action_name))
        yield
      end
      redirect_to logistics_path, notice: "Equipment record saved.", status: :see_other
    end

    def logistics_path
      event_logistics_path(@event, @attendee ? { attendee_id: @attendee.id } : { person_id: @person&.id })
    end

    def operation_failed(error)
      message = error.is_a?(ActiveRecord::RecordInvalid) ? error.record.errors.full_messages.to_sentence : error.message
      redirect_to logistics_path, alert: message, status: :see_other
    end
end
