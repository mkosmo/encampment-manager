require "test_helper"

class StaffHierarchyTest < ActiveSupport::TestCase
  test "orders siblings by surname, first name, grade and numeric CAPID while keeping branches together" do
    unit = CAPWATCH::Organization.create!(orgid: "100", name: "Example Wing")
    @event = Event.create!(name: "Camp", organization: unit, activity_director: Person.create!(local_name: "Director"))
    smith = assign("Smith", "Alex", "Maj", "101")
    later = assign("baker", "Sam", "Capt", "102")
    lead = assign("Baker", "Alex", "Maj", "103")
    higher_id = assign("Zulu", "Jo", "Capt", "1000", lead)
    lower_id = assign("ZULU", "jo", "Capt", "099", lead)
    captain = assign("Baker", "Alex", "Capt", "104")
    guest = @event.staff_assignments.create!(person: Person.create!(local_name: "Zoe Adams"))

    assert_equal [ guest, captain, lead, lower_id, higher_id, later, smith ],
      StaffHierarchy.new(@event).rows.map(&:position)
  end

  private
    def assign(last, first, rank, capid, manager = nil)
      member = CAPWATCH::Member.create!(name_last: last, name_first: first, rank: rank, capid: capid)
      @event.staff_assignments.create!(person: Person.create!(capwatch_member: member), manager: manager)
    end
end
