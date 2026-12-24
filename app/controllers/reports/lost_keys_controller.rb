class Reports::LostKeysController < Reports::BaseController
  def show
    authorize @event, :lost_keys?
    keys = @event.room_keys.where(dorm_room_id: policy(@event).visible_rooms.select(:id))
    losses = @event.room_key_losses.where(room_key_id: keys.select(:id))
      .includes(:room_key, :room_key_loan).order(created_at: :desc)
    @missing, @found = losses.partition { |loss| loss.found_at.nil? }
    @names = DormBed.occupant_names(@event, losses.filter_map { |loss| loss.room_key_loan&.person_id })
    @rooms = @missing.map { |loss| loss.room_key.dorm_room_id }.uniq.size
    @housing = @missing.count { |loss| loss.room_key_loan_id.nil? }
  end
end
