class HousingController < ApplicationController
  before_action :load_event

  def show
    authorize @event, :housing?
    load_housing
  end

  def building
    change("Building added.") { @event.dorm_buildings.create!(name: params.expect(:name)) }
  end

  def rename
    change("Building renamed.") { editable_building.update!(name: params.expect(:name)) }
  end

  def remove_building
    change("Building removed.") { editable_building.destroy! }
  end

  def room
    change("Room added.") { selected_building.dorm_rooms.new.configure!(room_attributes, params.expect(:beds)) }
  end

  def edit_room
    @event.with_lock do
      authorize @event, :housing?
      @room = selected_room
      @previous_suite = @room.suite
      @room.configure!(room_attributes, params.expect(:beds))
    end

    if request.format.turbo_stream?
      load_housing
      @building = @room.dorm_building
      @building_rooms = @rooms.fetch(@building.id)
      @room = @building_rooms.find { |room| room.id == @room.id }
      render :edit_room
    else
      redirect_to event_housing_path(@event), notice: "Room updated.", status: :see_other
    end
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotDestroyed, ArgumentError => error
    if request.format.turbo_stream? && @room
      render turbo_stream: turbo_stream.update(helpers.dom_id(@room, :message), helpers.tag.span(error.message, class: "text-scarlet", role: "alert")),
        status: :unprocessable_entity
    else
      redirect_to event_housing_path(@event), alert: error.message, status: :see_other
    end
  end

  def remove_room
    change("Room removed.") { selected_room.destroy! }
  end

  def exempt
    change("Marked as not needing a bed.") do
      @event.bed_exemptions.create!(person_id: params.expect(:exempt_person_id))
    end
  end

  def restore
    change("Bed required again.") do
      @event.bed_exemptions.find_by!(person_id: params.expect(:person_id)).destroy!
    end
  end

  def assign
    change("Bed assigned.") do
      bed = selected_bed
      raise ArgumentError, "That bed is already occupied." if bed.person_id

      bed.update!(person_id: params.expect(:person_id))
    end
  end

  def release
    change("Bed released.") do
      bed = selected_bed
      raise ArgumentError, "The occupant changed. Review the assignment." unless bed.person_id == params.expect(:person_id)

      bed.update!(person: nil)
    end
  end

  private
    def load_housing
      @rooms = policy(@event).visible_rooms.preload(:dorm_building, :dorm_beds).group_by(&:dorm_building_id)
      @restricted_buildings = restricted_building_ids
      @buildings = @event.dorm_buildings.order(:name).reject { |b| @restricted_buildings.include?(b.id) && !@rooms.key?(b.id) }
      @beds = @rooms.values.flatten.flat_map(&:dorm_beds)
      # A hidden assignment still rules out a second bed for the same person.
      assigned = @event.dorm_beds.where.not(person_id: nil).pluck(:person_id)
      eligible = DormBed.eligible_ids(@event)
      @off_roster = (assigned - eligible).to_set
      @names = DormBed.occupant_names(@event, (eligible - assigned) | @beds.filter_map(&:person_id))
      exempt_ids = @event.bed_exemptions.pluck(:person_id).to_set
      unassigned = @names.slice(*(eligible - assigned)).sort_by { |_, name| name.downcase }.map(&:reverse)
      @exempt, @people = unassigned.partition { |_, id| exempt_ids.include?(id) }
      open_beds, other = @beds.reject(&:person_id).partition(&:open?)
      spare_beds, unavailable = other.partition(&:spare?)
      @open_count = open_beds.size
      @spare_count = spare_beds.size
      @unavailable_count = unavailable.size
      @include_unavailable = params[:include_unavailable] == "1"
      choices = open_beds + spare_beds
      choices.concat(unavailable) if @include_unavailable
      @vacancies = choices.map do |bed|
        room = bed.dorm_room
        [ "#{room.dorm_building.name} · Room #{room.name} · Bed #{bed.number} · #{DormRoom::STATUSES.fetch(room.status)}", bed.id ]
      end
    end

    def load_event
      @event = Event.friendly.find(params[:event_id])
      response.headers["Cache-Control"] = "no-store"
    end

    def restricted_building_ids
      return Set.new if policy(@event).privileged_rooms?

      @restricted_buildings ||= @event.dorm_rooms.where(privileged: true).distinct.pluck(:dorm_building_id).to_set
    end

    def editable_building
      building = selected_building
      raise Pundit::NotAuthorizedError if restricted_building_ids.include?(building.id)

      building
    end

    def selected_bed
      @event.dorm_beds.where(dorm_room_id: policy(@event).visible_rooms.select(:id)).find(params.expect(:bed_id))
    end

    def selected_building
      building = @event.dorm_buildings.find(params.expect(:building_id))
      if restricted_building_ids.include?(building.id) && !building.dorm_rooms.exists?(privileged: false)
        raise ActiveRecord::RecordNotFound
      end
      building
    end

    def selected_room
      policy(@event).visible_rooms.find(params.expect(:room_id))
    end

    def room_attributes
      attributes = params.expect(room: %i[name suite status privileged])
      raise Pundit::NotAuthorizedError if attributes.key?(:privileged) && !policy(@event).privileged_rooms?

      attributes
    end

    def change(message)
      @event.with_lock do
        authorize @event, :housing?
        yield
      end
      redirect_to event_housing_path(@event), notice: message, status: :see_other
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotDestroyed, ArgumentError => error
      redirect_to event_housing_path(@event), alert: error.message, status: :see_other
    end
end
