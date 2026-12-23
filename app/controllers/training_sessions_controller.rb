class TrainingSessionsController < TrainingBaseController
  before_action :prepare_form, except: :destroy

  def new
    @session = @event.training_sessions.new(event_organization_id: params[:unit].presence_in(@units.keys))
    @date = @event.start_date || Date.current
  end

  def edit
    @session = draft
    @date = @session.starts_at.to_date
  end

  def create
    save_session(:new)
  end

  def update
    save_session(:edit)
  end

  def destroy
    change do
      row = draft
      row.lock_version = params.expect(:lock_version)
      row.destroy!
    end
    saved
  end

  private
    def prepare_form
      raise ActiveRecord::RecordNotFound unless @edition

      return if request.format.json? && action_name.in?(%w[create update])

      @units = @event.training_mode == "organization" ? @event.event_organizations.paths : {}
    end

    def draft
      @event.training_sessions.where(published: false).find(params[:id])
    end

    def repeat_sessions
      first = @session.starts_at.to_date
      last = Date.iso8601(params.expect(:repeat_until))
      unless last.between?(first, first + 59)
        @session.errors.add(:base, "Choose an end date within 60 days of the first session.")
        raise ActiveRecord::RecordInvalid, @session
      end
      (first.next_day..last).each do |day|
        copy = @session.dup
        copy.set_times(day.iso8601, @first, @last)
        next if copy.save

        @session.errors.add(:base, "Invalid time on #{day}. No sessions saved.")
        raise ActiveRecord::RecordInvalid, @session
      end
    rescue Date::Error
      @session.errors.add(:base, "Invalid repeat date.")
      raise ActiveRecord::RecordInvalid, @session
    end

    def save_session(view)
      fields = params.expect(training_session: [
        :code, :title, :location, :uniform, :instructor, :credit_minutes, :event_organization_id,
        :date, :start_time, :end_time, { codes: [] }
      ])
      fields.delete(:code) if fields.key?(:codes)
      @date, @first, @last = fields.values_at(:date, :start_time, :end_time)
      change do
        @session = view == :new ? @event.training_sessions.new : draft
        @session.lock_version = params.expect(:lock_version) if view == :edit
        @session.assign_attributes(fields.except(:date, :start_time, :end_time))
        @session.title = @session.codes.filter_map { |key| @edition.catalog.dig(key, "title") }.join(" / ") if @session.title.blank?
        @session.set_times(@date.to_s, @first.to_s, @last.to_s)
        @session.save!
        repeat_sessions if view == :new && params[:repeat_until].present?
      end
      saved
    rescue ActiveRecord::RecordInvalid
      if request.format.json?
        render json: { error: @session.errors.full_messages.to_sentence }, status: :unprocessable_content
      else
        render view, status: :unprocessable_content
      end
    end

    def saved
      if request.format.json?
        calendar = TrainingCalendar.new(TrainingReview.new(@event))
        render json: calendar.snapshot.merge(saved_id: @session&.id)
      else
        redirect_to event_training_schedule_path(@event, draft: 1, view: "list",
          anchor: @session && helpers.dom_id(@session)), status: :see_other
      end
    end
end
