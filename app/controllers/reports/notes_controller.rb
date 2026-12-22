class Reports::NotesController < Reports::BaseController
  include MemberNoteDisplay

  def show
    load_summary({})
  end

  def search
    filters = params.permit(:person_search, :author_search, :note_text, :classification, :from, :until, :order, :limit, :page)
    load_summary(filters.to_h)
    render :show
  end

  private
    def load_summary(filters)
      authorize @event, :notes_summary?
      @summary = Reports::NotesSummary.new(@event, policy(@event), filters)
      if action_name == "search" && params[:show_privileged].present?
        raise Pundit::NotAuthorizedError unless @summary.privileged?

        warden.session(:user)["show_privileged_notes"] = params[:show_privileged] == "1"
      end
      @redact_privileged = redact_privileged?
      @summary.load_page(redact: @redact_privileged)
      ids = @summary.notes.map(&:person_id).uniq.select { |id| policy(@event).operations.allows?("details", id) }
      @attendees = @event.attendees.where(person_id: ids).includes(:person).index_by(&:person_id)
    end
end
