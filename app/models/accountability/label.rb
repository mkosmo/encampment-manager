module Accountability
  class Label
    STATIONS = [
      "Admin Table", "Medical Table", "Chaplain Table", "Contraband / Bag Check",
      "Collect Merchandise", "Luggage dropped", "PA Photo"
    ].freeze

    def initialize(profile)
      @profile = profile
    end

    def category
      return [ "CADET", "STUDENT" ] if @profile.student?
      return [ "UNASSIGNED", "ROSTER" ] if @profile.roles.empty?
      return [ "CADET", "CADRE" ] if @profile.cadet?

      [ @profile.capid.present? ? "SENIOR" : "GUEST", "STAFF" ]
    end

    def title
      @profile.roles.map(&:first).uniq.join(" / ")
    end

    def organization_paths
      if @profile.cadet? && !@profile.student? && @profile.paths.empty?
        return @profile.roles.filter_map(&:second).uniq
      end

      @profile.paths.map { |path| path.split(" › ").reverse.join(", ") }
    end

    def name
      if (member = @profile.person.capwatch_member)
        formatted_name(member.rank, member.name_last, member.name_first, member.name_middle)
      elsif (student = @profile.student) && @profile.person.display_name.blank?
        formatted_name(student.grade, student.last_name, student.first_name)
      else
        @profile.name
      end
    end

    private
      def formatted_name(rank, last, first, middle = nil)
        return @profile.name if last.blank? || first.blank?

        [ rank, "#{last},", first, middle.to_s.strip.first ].compact_blank.join(" ")
      end
  end
end
