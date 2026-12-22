class ApparelExclusionsController < ApplicationController
  before_action :load_event

  def edit
    load_recipient
    @excluded = @records.pluck(:item_key)
  end

  def update
    @event.with_lock do
      load_recipient
      choices = params.require(:items)
      keys = @items.pluck("key")
      unless choices.is_a?(ActionController::Parameters) && choices.keys.sort == keys.sort &&
          choices.values.all? { |value| %w[none standard].include?(value) }
        return head :unprocessable_content
      end

      keys.each do |key|
        record = @records.find_by(item_key: key)
        if choices[key] == "none"
          @records.create!(item_key: key) unless record
        else
          record&.destroy!
        end
      end
    end
    redirect_to @back, notice: "Apparel updated for #{@name}.", status: :see_other
  end

  private
    def load_event
      response.headers["Cache-Control"] = "no-store"
      @event = Event.friendly.find(params[:event_id])
    end

    def load_recipient
      id = params[:person_id]
      student = @event.students.find_by(person_id: id)
      if student
        authorize @event, @event.shirt_sizes_locked? ? :lock_shirt_sizes? : :manage_roster?
        @name = student.display_name
        @size = student.effective_shirt_size
        @back = @event.shirt_sizes_locked? ? event_shirt_sizes_path(@event, student_id: student.id) : edit_event_student_path(@event, student)
      else
        authorize @event, :manage_staff?
        person = @event.activity_director_id == id ? @event.activity_director : @event.staff_assignments.find_by!(person_id: id).person
        @name = person.staff_name
        @size = @event.staff_shirt_sizes.find_by(person: person)&.size
        @back = event_staff_shirt_sizes_path(@event)
      end
      @items = ApparelPlan.new(@event).items_for(id, student: student.present?)
      @records = @event.apparel_exclusions.where(person_id: id)
    end
end
