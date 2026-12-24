class RoomKeysController < ApplicationController
  before_action :load_event

  def show
    authorize @event, :housing?
    if request.format.json?
      raise ActiveRecord::RecordNotFound unless policy(@event).operations.allows?("equipment_directory")
      return render json: [] if params[:person_search].blank?

      load_recipients
      return render json: @people
    end

    @inventory = RoomKeyInventory.new(@event, policy(@event).visible_rooms)
    @lost, usable = @inventory.keys.partition(&:current_loss)
    @out, @available = usable.partition(&:current_loan)
    @outstanding_count = @out.size
    @tab = params[:tab].presence_in(%w[inventory issue returns history losses]) || (@inventory.keys.empty? ? "inventory" : "issue")
    case @tab
    when "issue"
      load_recipients
    when "returns"
      if params[:capid].present? || params[:person_id].present?
        holders = Person.where(id: @out.map { |key| key.current_loan.person_id })
        holder = params[:capid].present? ? holders.find_by(capid: params.expect(:capid)) : holders.find_by(id: params.expect(:person_id))
        @filtered_returns = true
        @out = @out.select { |key| key.current_loan.person_id == holder&.id }
      end
      @names = DormBed.occupant_names(@event, @out.map { |key| key.current_loan.person_id })
    when "losses"
      @losses = @event.room_key_losses.where(room_key_id: @lost.map(&:id), found_at: nil).includes(:room_key_loan).order(:created_at)
      ids = @losses.filter_map { |loss| loss.room_key_loan&.person_id } + @out.map { |key| key.current_loan.person_id }
      @names = DormBed.occupant_names(@event, ids)
      @loss_options = usable.map do |key|
        loan = key.current_loan
        @selected_custody = "#{key.id}:#{loan.id}" if loan && loan.id == params[:loan_id]
        [ "#{key.label} · #{loan ? @names.fetch(loan.person_id) : "Housing inventory"}", "#{key.id}:#{loan&.id}" ]
      end
    when "history"
      loans = history_scope.order(created_at: :desc, id: :desc)
      @page = Pagy::Offset.new(count: loans.count, limit: 50, page: [ params[:page].to_i, 1 ].max)
      @loans = loans.offset(@page.offset).limit(@page.limit).preload(
        room_key: { dorm_room: :dorm_building }, user: { person: :capwatch_member }, returned_by: { person: :capwatch_member }
      ).to_a
    end
  end

  def holder
    authorize @event, :housing?
    access = policy(@event)
    person = key_holder(access.operations)
    return render json: { room: nil, available: [], issued: [], held: [] } if person.new_record?

    rooms = access.visible_rooms
    room = rooms.preload(:dorm_building).find_by(id: @event.dorm_beds.where(person: person).select(:dorm_room_id))
    keys = room ? room.room_keys.where(event: @event).where.missing(:current_loss).preload(:current_loan).order(:number) : []
    out, free = keys.partition(&:current_loan)
    available = free.map { |key| { id: key.id, label: key.label } }
    names = DormBed.occupant_names(@event, out.map { |key| key.current_loan.person_id })
    issued = out.map { |key| { label: key.label, holder: names.fetch(key.current_loan.person_id) } }
    held = visible_keys(access).joins(:current_loan).merge(RoomKeyLoan.where(person: person))
      .preload(dorm_room: :dorm_building).map(&:label).sort
    render json: { room: room && "#{room.dorm_building.name}/#{room.name}", available: available, issued: issued, held: held }
  end

  def inventory
    change("inventory") do |access|
      inventory = RoomKeyInventory.new(@event, access.visible_rooms)
      counts = params.expect(counts: {}).to_h
      tags = params[:tags] ? params.expect(tags: {}).to_h : {}
      inventory.save!(counts, tags, params.expect(:revision))
      "Key inventory saved."
    end
  end

  def issue
    change("issue") do |access|
      keys = visible_keys(access).preload(:current_loan).find(selected_ids)
      if keys.any?(&:current_loan) || @event.room_key_losses.exists?(room_key_id: keys.map(&:id), found_at: nil)
        raise ArgumentError, "A selected key is unavailable. No keys were issued."
      end
      person = key_holder(access.operations)
      person.save! if person.new_record?
      keys.each { |key| key.loans.create!(event: @event, person: person, user: current_user) }
      "Checked out #{helpers.pluralize(keys.size, 'key')} to #{DormBed.occupant_names(@event, [ person.id ])[person.id]}."
    end
  end

  def check_in
    change("returns") do |access|
      # Match the exact loans displayed, even if a key has since been reissued.
      loans = @event.room_key_loans.where(room_key_id: visible_keys(access).select(:id)).find(selected_ids)
      if loans.any? { |loan| loan.returned_at || loan.lost_at }
        raise ArgumentError, "A selected key is no longer checked out. Review the outstanding keys."
      end
      now = Time.current
      loans.each { |loan| loan.update!(returned_at: now, returned_by: current_user) }
      "Checked in #{helpers.pluralize(loans.size, 'key')}."
    end
  end

  def report_loss
    change("losses") do |access|
      key_id, loan_id = params.expect(:custody).split(":", 2)
      key = visible_keys(access).find(key_id)
      RoomKeyLoss.report!(key, loan_id, current_user)
      "Marked #{key.label} as lost."
    end
  end

  def recover
    change("losses") do |access|
      loss = @event.room_key_losses.where(room_key_id: visible_keys(access).select(:id)).find(params.expect(:loss_id))
      loss.recover!(params.expect(:destination), current_user)
      "Returned #{loss.key_label} to #{loss.destination == "holder" ? "the original holder" : "inventory"}."
    end
  end

  private
    def history_scope
      @filters = params.permit(:room, :key, :holder).to_h.transform_values { |value| value.to_s.strip }.compact_blank
      keys = @inventory.keys
      loans = @event.room_key_loans.where(room_key_id: keys.map(&:id))
      @names = DormBed.occupant_names(@event, loans.distinct.pluck(:person_id))
      rooms = @inventory.rooms.to_h { |room| [ room.id, "#{room.dorm_building.name}/#{room.name}" ] }
      labels = keys.to_h { |key| [ key.id, key.label ] }
      @choices = { room: rooms.values, key: labels.values, holder: @names.values.sort_by(&:downcase) }

      if @filters[:room]
        room_ids = matching_ids(rooms, @filters[:room]).to_set
        loans = loans.where(room_key_id: keys.filter_map { |key| key.id if room_ids.include?(key.dorm_room_id) })
      end
      if (query = @filters[:key])
        ids = keys.filter_map { |key| key.id if "##{key.number}" == query || key.tag&.casecmp?(query) }
        loans = loans.where(room_key_id: ids.presence || matching_ids(labels, query))
      end
      loans = loans.where(person_id: matching_ids(@names, @filters[:holder])) if @filters[:holder]
      loans
    end

    def matching_ids(labels, query)
      exact = labels.select { |_, label| label.casecmp?(query) }
      return exact.keys if exact.any?

      words = query.downcase.split
      labels.filter_map { |id, label| id if words.all? { |word| label.downcase.include?(word) } }
    end

    def load_event
      no_store
      @event = Event.friendly.find(params[:event_id])
    end

    def visible_keys(access)
      @event.room_keys.where(dorm_room_id: access.visible_rooms.select(:id))
    end

    def selected_ids
      ids = params.permit(selected: [])[:selected].to_a.compact_blank.uniq
      raise ArgumentError, "Select at least one key." if ids.empty?

      ids
    end

    def load_recipients
      operations = policy(@event).operations
      @directory = operations.allows?("equipment_directory")
      @search = params[:person_search].to_s.strip if @directory
      ids = if @search.present?
        operations.key_recipients.search_for_event(@event, @search).limit(51).pluck(:id)
      else
        DormBed.eligible_ids(@event) | @event.attendees.pluck(:person_id)
      end
      @people = DormBed.occupant_names(@event, ids).map { |id, name| [ name, id ] }
      @people.concat(unlinked_members) if @search.present?
      @people.sort_by! { |name, _| [ name.end_with?(" · #{@search}") ? 0 : 1, name.downcase ] }
      @truncated = @search.present? && @people.size > 50
      @people = @people.first(50) if @truncated
    end

    def unlinked_members
      members = CAPWATCH::Member.where.missing(:person).where.not(capid: [ nil, "" ])
      @search.first(150).split.first(10).each do |term|
        members = members.where(
          "capwatch_members.capid ILIKE :q OR name_first ILIKE :q OR name_last ILIKE :q",
          q: "%#{Person.sanitize_sql_like(term)}%"
        )
      end
      members.order(:capid).limit(51).map do |member|
        name = Person.new(capwatch_member: member).staff_name
        [ "#{name} · #{member.capid}", "capid:#{member.capid}" ]
      end
    end

    def key_holder(operations)
      identifier = params.expect(:person_id)
      return operations.key_recipients.find(identifier) unless identifier.start_with?("capid:")
      raise ActiveRecord::RecordNotFound unless operations.allows?("equipment_directory")

      member = CAPWATCH::Member.find_by!(capid: identifier.delete_prefix("capid:"))
      Person.find_or_initialize_by(capid: member.capid)
    end

    def change(tab)
      message = @event.with_lock do
        authorize @event, :housing?
        yield policy(@event)
      end
      redirect_to event_room_keys_path(@event, tab: tab), notice: message, status: :see_other
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotDestroyed, ArgumentError => error
      message = error.respond_to?(:record) ? error.record.errors.full_messages.to_sentence : error.message
      redirect_to event_room_keys_path(@event, tab: tab), alert: message, status: :see_other
    end
end
