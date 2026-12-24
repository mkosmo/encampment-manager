class RoomKeyInventory
  attr_reader :rooms, :keys

  def initialize(event, visible_rooms)
    @event = event
    @rooms = visible_rooms.preload(:dorm_building, room_keys: [ :current_loan, :current_loss ]).sort_by do |room|
      [ room.dorm_building.name.downcase, room.name.downcase ]
    end
    @keys = rooms.flat_map { |room| room.room_keys.sort_by(&:number) }
  end

  # Prevent an old spreadsheet from undoing another operator's changes.
  def revision
    Digest::SHA256.hexdigest([ rooms.map(&:id), keys.map { |key| [ key.id, key.tag ] } ].to_json)
  end

  def save!(counts, tags, expected_revision)
    raise ArgumentError, "Inventory changed. Review the current counts and tags." unless revision == expected_revision

    by_room = rooms.index_by(&:id)
    by_key = keys.index_by(&:id)
    raise ActiveRecord::RecordNotFound unless (counts.keys - by_room.keys).empty? && (tags.keys - by_key.keys).empty?

    counts.each do |id, value|
      room = by_room.fetch(id)
      count = Integer(value.to_s, 10, exception: false)
      raise ArgumentError, "Enter a total of 0 to 500 keys per room." unless count&.between?(0, 500)

      room.room_keys.select { |key| key.number > count }.each do |key|
        raise ArgumentError, "Cannot remove a key with checkout history." if key.loans.exists?

        raise ArgumentError, "Cannot remove a key with loss history." if key.losses.exists?

        key.destroy!
      end
      ((room.room_keys.size + 1)..count).each do |number|
        room.room_keys.create!(event: @event, number: number)
      end
    end
    tags.each do |id, tag|
      raise ArgumentError, "Enter a valid key tag." unless tag.is_a?(String)

      key = by_key.fetch(id)
      next if key.destroyed? || key.tag == tag.strip.presence

      raise ArgumentError, "Check in a key before changing its tag." if key.current_loan

      raise ArgumentError, "Recover a lost key before changing its tag." if key.current_loss

      key.update!(tag: tag)
    end
  end
end
