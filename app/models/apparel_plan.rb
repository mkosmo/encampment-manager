class ApparelPlan
  include ActiveModel::Model

  DEFAULT = [ { "name" => "T-shirt", "students" => 1, "flight_staff" => 1, "staff" => 1 } ].freeze
  FLIGHT_KIT = [
    { "name" => "Coyote T-shirt", "students" => 0, "flight_staff" => 1, "staff" => 2 },
    { "name" => "Flight T-shirt", "by_color" => "1", "students" => 2, "flight_staff" => 1, "staff" => 0 },
    { "name" => "Hoodie", "students" => 1, "flight_staff" => 1, "staff" => 1 }
  ].freeze
  attr_reader :items, :colors, :assignments, :flights

  def initialize(event)
    @event = event
    @items = event.apparel_plan.fetch("items", DEFAULT).deep_dup
    # Existing plans predate item keys. Keep the same key when an item is renamed.
    @items.each { |item| item["key"] ||= self.class.legacy_key(item["name"]) }
    ids = event.event_organizations.where(student_assignable: true).pluck(:id)
    @flights = event.event_organizations.paths.slice(*ids)
    @colors = event.apparel_plan.fetch("colors", {}).slice(*ids)
    @assignments = event.apparel_plan.fetch("assignments", {})
  end

  def self.legacy_key(name)
    Digest::SHA256.hexdigest(name.downcase)
  end

  def items_for(person_id, student:)
    category = student ? "students" : (assignments[person_id] ? "flight_staff" : "staff")
    items.filter_map do |item|
      quantity = item.fetch(category)
      item.merge("quantity" => quantity) if quantity.positive?
    end
  end

  def staff
    @staff ||= begin
      people = @event.staff_assignments.includes(person: :capwatch_member).map(&:person)
      people << @event.activity_director if @event.activity_director
      people.sort_by { |person| person.staff_name.downcase }.index_by(&:id)
    end
  end

  def save(input)
    existing = items.index_by { |item| item["key"] }
    @items = input.fetch(:items, {}).values.map(&:to_h).reject { |item| item["name"].blank? }
    @items.each do |item|
      previous = existing.values.find { |old| old["name"].casecmp?(item["name"].strip) }
      key = item["key"].presence || previous&.fetch("key")
      item["key"] = existing.key?(key) ? key : SecureRandom.uuid
    end
    @colors = input.fetch(:colors, {}).to_h.slice(*flights.keys).transform_values(&:strip).compact_blank
    @assignments = input.fetch(:assignments, {}).to_h.slice(*staff.keys).compact_blank
    return false unless valid?

    @event.update!(apparel_plan: { items: items, colors: colors, assignments: assignments })
  end

  validate do
    errors.add(:base, "Enter at least one item.") if items.empty?
    items.each do |item|
      item["name"] = item["name"].strip
      %w[students flight_staff staff].each do |key|
        value = Integer(item[key].to_s, 10, exception: false)
        errors.add(:base, "Quantities must be whole numbers from 0 to 99.") unless value&.between?(0, 99)
        item[key] = value
      end
      if item["by_color"] == "1" && item["staff"] != 0
        errors.add(:base, "Other staff cannot receive a flight-color item.")
      end
    end
    errors.add(:base, "Duplicate apparel item.") if items.uniq { |item| item["key"] }.size != items.size
    names = items.map { |item| item["name"].downcase }
    errors.add(:base, "Use distinct item names.") unless names.uniq == names
    if (names + colors.values).any? { |text| text.length > 60 || text.match?(/\A[=+@-]|[[:cntrl:]]/) }
      errors.add(:base, "Use short names and colors without leading formula characters.")
    end
    errors.add(:base, "Select flights from this event.") unless (assignments.values - flights.keys).empty?
  end
end
