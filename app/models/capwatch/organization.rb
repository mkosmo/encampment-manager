module CAPWATCH
  class Organization < Record
    self.table_name = "capwatch_organizations"

    has_many :members, foreign_key: :orgid, primary_key: :orgid

    scope :alphabetical, -> { order(arel_table[:name].lower, :region, :wing, :unit) }

    def charter_number
      return unless region.present? && wing.present? && unit.present?

      number = unit.strip
      number = number.rjust(3, "0") if number.match?(/\A\d+\z/)
      [ region.strip, wing.strip, number ].join("-").upcase
    end

    def display_name
      charter = charter_number
      label = name.to_s.squish
      return charter || "ORGID #{orgid}" if label.empty?

      # CAPWATCH often supplies all caps. Keep mixed-case names as entered.
      if label == label.upcase
        label = label.gsub(/\b[A-Z]+\b/) do |word|
          word.match?(/\A(?:HQ|CAP|USAF|AFB|JROTC|ROTC|[IVX]+)\z/) ? word : word.capitalize
        end
      end
      charter ? "#{label} (#{charter})" : label
    end

    def unit_filters
      level = record_type == "FLIGHT" ? "FLIGHT" : scope.to_s.strip.upcase
      { level: level, region: region&.strip, wing: wing&.strip }
    end

    # NextLevel is the parent ORGID. Region HQs reference themselves, so use
    # UNION (distinct) to stop at already visited nodes, including malformed cycles.
    def self.including_descendants_of(roots)
      where(<<~SQL, roots)
        orgid IN (
          WITH RECURSIVE tree(orgid) AS (
            SELECT orgid FROM capwatch_organizations WHERE orgid IN (?)
            UNION
            SELECT child.orgid FROM capwatch_organizations child
            JOIN tree ON child.next_level::text = tree.orgid
          )
          SELECT orgid FROM tree
        )
      SQL
    end
  end
end
