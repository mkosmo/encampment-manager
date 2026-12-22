module MemberNoteDisplay
  private
    def load_note_history(person_id)
      @classes ||= policy(@event).note_classifications(person_id)
      @notes = @event.member_notes.where(person_id: person_id, classification: @classes)
        .includes(author: { person: :capwatch_member }, edited_by: { person: :capwatch_member }).order(created_at: :desc, id: :desc).to_a
      @redact_privileged = redact_privileged?
    end

    def redact_privileged?
      warden.session(:user)["show_privileged_notes"] != true
    end
end
