require "test_helper"

class TwoFactorRulesTest < ActiveSupport::TestCase
  test "viewer access is optional and admin access wins at every level" do
    person = Person.create!(local_name: "Staff")
    person.role_assignments.create!(scope_type: "global", role: "viewer")
    assert_not TwoFactorRules.required_for?(person)
    %w[REGION WING GROUP UNIT].each_with_index do |level, i|
      org = CAPWATCH::Organization.create!(orgid: i.to_s, scope: level)
      grant = person.role_assignments.create!(role: "admin", scope_type: "organization", organization: org)
      assert TwoFactorRules.required_for?(person)
      grant.destroy!
    end
    event = Event.create!(activity_director: Person.create!(local_name: "Director"), name: "Camp", organization: CAPWATCH::Organization.first)
    person.role_assignments.create!(scope_type: "event", role: "admin", event: event)
    assert TwoFactorRules.required_for?(person)
    TwoFactorRules.update!([ "wing:admin" ])
    assert_not TwoFactorRules.required_for?(person)
    wing = CAPWATCH::Organization.find_by!(scope: "WING")
    person.role_assignments.create!(role: "admin", scope_type: "organization", organization: wing)
    assert TwoFactorRules.required_for?(person)
    assert_raises(ArgumentError) { TwoFactorRules.update!([ "unknown:admin" ]) }
  end
end
