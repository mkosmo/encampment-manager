class CommandDashboard
  attr_reader :now, :day, :counts, :groups, :window, :assigned, :signed_in, :check, :check_counts,
    :meals, :served, :next_meal, :unhoused, :outstanding, :roster_size, :eligible

  def initialize(event)
    @now = Time.current.in_time_zone(event.meal_time_zone)
    if event.start_date && now.to_date.between?(event.start_date, event.end_date)
      @day = "Day #{(now.to_date - event.start_date).to_i + 1} of #{(event.end_date - event.start_date).to_i + 1}"
    end

    eligible_ids = DormBed.eligible_ids(event)
    @eligible = eligible_ids.size
    @unhoused = (eligible_ids - event.dorm_beds.pluck(:person_id)).size
    @outstanding = event.equipment_issues.where(returnable: true, returned_at: nil).count
    @meals = event.meals.where(closed_at: nil).order(:created_at).load
    @served = meals.totals
    @next_meal = event.scheduled_meals.where(meal_id: nil).where("starts_at > ?", now).order(:starts_at).first
    return unless event.roster_frozen_at

    people = event.attendees.includes(person: :capwatch_member).to_a
    @roster_size = people.size
    @counts = Hash.new(0).merge(people.map(&:report_status).tally)
    @counts["late"] = people.count(&:expected_late?)
    @counts["overdue"] = people.count { |a| a.status == "away" && a.overdue? }
    @groups = Hash.new(0)
    profiles = Accountability::Roster.new(event).profiles(people.select { |a| a.status == "present" })
    profiles.each_value do |profile|
      key = if profile.student? || profile.attendee.student?
        "student"
      else
        (profile.staff_groups - [ "staff" ]).first || "other"
      end
      @groups[key] += 1
    end

    @window = event.current_arrival_window
    if window
      arrivals = people.select { |a| a.arrival_window_id == window.id }
      @assigned = arrivals.size
      @signed_in = arrivals.count(&:signed_in_at)
    end
    @check = event.attendance_checks.find_by(closed_at: nil)
    @check_counts = check.entries.group(:status).count if check
  end
end
