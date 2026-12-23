class TrainingSchedulesController < TrainingBaseController
  def show
    @editor = policy(@event).manage_training?
    @can_preview = policy(@event).training_draft?
    raise Pundit::NotAuthorizedError if params[:draft] == "1" && !@can_preview

    @draft = @can_preview && (params[:draft] == "1" || !@event.training_published_at)
    unless @edition
      if @editor
        TrainingEdition.baseline
        @editions = TrainingEdition.order(created_at: :desc)
      end
      return
    end
    return unless @draft || @event.training_published_at

    @review = TrainingReview.new(@event, published: !@draft)
    @unit = params[:unit].presence_in(@review.paths.keys)
    if (@draft && @editor && params[:view] != "list") || (!@draft && params[:view] == "calendar")
      @calendar = TrainingCalendar.new(@review)
      @session = @event.training_sessions.build if @draft
      @units = @review.paths
      @date = params[:day].presence
      @date ||= Date.current if !@draft && @review.days.include?(Date.current)
      @date ||= @event.start_date || @review.days.first || Date.current
      return
    end

    @rows = @unit ? @review.for_unit(@unit) : @review.sessions
    @dates = @rows.map { |row| row.starts_at.to_date }.uniq
    @rows = @rows.select { |row| row.starts_at.to_date.iso8601 == params[:day] } if params[:day].present?
  end

  def configure
    change do
      raise ActiveRecord::StaleObjectError if @edition
      @event.update!(training_edition: TrainingEdition.find(params.expect(:edition_id)),
        training_mode: params.fetch(:training_mode, @event.training_mode))
    end
    redirect_to event_training_schedule_path(@event, draft: 1), status: :see_other
  end

  def mode
    change { @event.update!(training_mode: params.expect(:training_mode)) }
    redirect_to event_training_schedule_path(@event, draft: 1), notice: "Draft scheduling mode saved.", status: :see_other
  rescue ActiveRecord::RecordInvalid => error
    redirect_to event_training_schedule_path(@event, draft: 1), alert: error.message, status: :see_other
  end

  def copy
    return copy_day if params[:source_day].present?

    count = change do
      raise ActiveRecord::RecordNotFound unless @edition && @event.training_mode == "organization"

      source = @event.event_organizations.find(params.expect(:source_id))
      target = @event.event_organizations.find(params.expect(:target_id))
      if source == target
        return redirect_to event_training_schedule_path(@event, draft: 1), alert: "Choose two different organizations."
      end

      TrainingReview.new(@event).copy_to(source, target)
    end
    redirect_to event_training_schedule_path(@event, draft: 1, unit: params[:target_id]),
      notice: "Copied #{count} draft sessions. Review the destination for conflicts.", status: :see_other
  end

  def revert
    first = Date.iso8601(params.expect(:day).to_s)
    days = { "day" => 1, "week" => 7 }[params.expect(:view)]
    return head :bad_request unless days && first.iso8601 == params[:day]

    result = change do
      raise ActiveRecord::RecordNotFound unless @edition && @event.training_published_at

      review = TrainingReview.new(@event)
      unless params[:revision] == review.revision && params[:publication] == @event.training_published_at.iso8601(6)
        raise ActiveRecord::StaleObjectError
      end

      plan = TrainingScheduleRevert.new(@event, review, dates: first...(first + days), audience: params.expect(:audience))

      if params[:confirmed] == true
        plan.apply!
        TrainingCalendar.new(TrainingReview.new(@event)).snapshot
      else
        { remove: plan.remove.size, restore: plan.restore.size }
      end
    end
    render json: result
  rescue Date::Error
    head :bad_request
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotDestroyed, TrainingScheduleRevert::IncompatibleMode => error
    render json: { error: "Nothing reverted. #{error.message}" }, status: :unprocessable_content
  end

  def publish
    change do
      raise ActiveRecord::RecordNotFound unless @edition

      review = TrainingReview.new(@event)
      raise ActiveRecord::StaleObjectError unless params[:revision] == review.revision
      if review.sessions.empty? || (review.issues? && params[:acknowledge] != "1")
        return redirect_to event_training_schedule_path(@event, draft: 1), alert: "Add sessions and review outstanding requirements before publishing."
      end

      @event.training_sessions.where(published: true).destroy_all
      review.sessions.each do |session|
        copy = session.dup
        copy.published = true
        copy.save!
      end
      @event.update!(training_published_at: Time.current, published_training_mode: @event.training_mode)
    end
    redirect_to event_training_schedule_path(@event), notice: "Training schedule published.", status: :see_other
  end

  private
    def copy_day
      source = Date.iso8601(params.expect(:source_day))
      target = Date.iso8601(params.expect(:target_day))
      raise Date::Error if source == target

      count = change do
        raise ActiveRecord::RecordNotFound unless @edition

        review = TrainingReview.new(@event)
        raise ActiveRecord::StaleObjectError unless params[:revision] == review.revision

        review.copy_day(source, target)
      end
      redirect_to event_training_schedule_path(@event, draft: 1, day: target.iso8601),
        notice: "Copied #{count} draft sessions. Check the destination for conflicts.", status: :see_other
    rescue Date::Error
      redirect_to event_training_schedule_path(@event, draft: 1), alert: "Choose two different dates.", status: :see_other
    rescue ActiveRecord::RecordInvalid => error
      redirect_to event_training_schedule_path(@event, draft: 1), alert: "No sessions copied. #{error.message}", status: :see_other
    end
end
