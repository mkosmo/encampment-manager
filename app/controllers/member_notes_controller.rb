class MemberNotesController < ApplicationController
  include MemberNoteDisplay

  before_action :load_event

  def index
    skip_policy_scope # load_note_history restricts the event, person and classifications.
    load_member
    load_note_history(@person.id)
    @attendee = @event.attendees.find_by(person_id: @person.id) if policy(@event).operations.allows?("details", @person.id)
    @name = @person.display_name || @event.students.find_by(person: @person)&.display_name || @attendee&.name
  end

  def redaction
    load_member
    raise Pundit::NotAuthorizedError unless visible_notes.exists?(classification: "privileged")

    destination = event_member_notes_path(@event, @person)
    if params[:source] == "attendee"
      raise Pundit::NotAuthorizedError unless policy(@event).operations.allows?("details", @person.id)

      destination = event_attendee_path(@event, @event.attendees.find_by!(person: @person))
    end
    warden.session(:user)["show_privileged_notes"] = params[:show] == "1"
    redirect_to destination, status: :see_other
  end

  def create
    change do |classification|
      @event.member_notes.create!(person: @person, author: current_user, classification: classification,
        note_text: params.expect(:note_text).strip)
    end
  end

  def update
    change do |classification|
      note = visible_notes.find_by(id: params.expect(:id))
      raise Pundit::NotAuthorizedError unless note
      raise ActiveRecord::StaleObjectError.new(note, "update") unless params[:revision].to_s == note.lock_version.to_s

      note.update!(classification: classification)
    end
  end

  private
    def load_event
      response.headers["Cache-Control"] = "no-store"
      @event = Event.friendly.find(params.expect(:event_id))
    end

    def load_member
      authorize @event, :show?
      id = params.expect(:member_id)
      @classes = policy(@event).note_classifications(id)
      raise Pundit::NotAuthorizedError if @classes.empty?

      @person = Person.find(id)
    end

    def visible_notes
      @event.member_notes.where(person: @person, classification: @classes)
    end

    def change
      @event.with_lock do
        load_member
        classification = params.expect(:classification)
        raise Pundit::NotAuthorizedError unless @classes.include?(classification)

        yield classification
      end
      redirect_to event_member_notes_path(@event, @person), notice: "Note saved.", status: :see_other
    rescue ActiveRecord::StaleObjectError
      redirect_to event_member_notes_path(@event, @person), alert: "Classification changed. Review the note again.", status: :see_other
    rescue ActiveRecord::RecordInvalid
      redirect_to event_member_notes_path(@event, @person), alert: "Enter a note of up to 4,000 characters.", status: :see_other
    end
end
