module Weather
  class Alerts
    PRIORITY = %w[Warning Watch Advisory].freeze
    Item = Data.define(:event, :kind, :area, :headline, :description, :instruction, :expires_at)
    attr_reader :point, :items, :checked_at

    def self.point(lat, lon)
      return unless lat.is_a?(Numeric) && lat.between?(-90, 90)
      return unless lon.is_a?(Numeric) && lon.between?(-180, 180)

      format("%.4f,%.4f", lat, lon)
    end

    def initialize(point, data, now: Time.current)
      @point = point
      @items = []
      return unless data.is_a?(Hash) && data["type"] == "FeatureCollection" && data["features"].is_a?(Array)

      @checked_at = Time.at(data.fetch("checked_at")).utc
      @complete = !data.dig("pagination", "next")
      data["features"].each do |feature|
        item = parse(feature.fetch("properties"), now)
        @items << item if item
      rescue KeyError, ArgumentError, TypeError, NoMethodError
        @complete = false
      end
      @items.sort_by! { |item| [ PRIORITY.index(item.kind), item.expires_at ] }
    rescue KeyError, ArgumentError, TypeError, RangeError
      @complete = false
    end

    def complete? = !!@complete

    private
      def parse(properties, now)
        return unless properties.fetch("status") == "Actual"
        return if properties.fetch("messageType") == "Cancel"

        event = properties.fetch("event")
        kind = PRIORITY.find { |suffix| event.end_with?(suffix) }
        return unless kind

        expires_at = Time.iso8601(properties.fetch("expires"))
        return if expires_at <= now
        return if properties["ends"] && Time.iso8601(properties["ends"]) <= now

        Item.new(event, kind, properties["areaDesc"], properties["headline"], properties["description"],
          properties["instruction"], expires_at)
      end
  end
end
