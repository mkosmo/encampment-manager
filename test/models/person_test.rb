require "test_helper"

class PersonTest < ActiveSupport::TestCase
  test "reads membership and contact data directly from CAPWATCH" do
    organization = CAPWATCH::Organization.create!(orgid: "12", name: "Unit A")
    member = CAPWATCH::Member.create!(capid: "001", name_first: "Alex", name_last: "Smith",
      rank: "Capt", orgid: organization.orgid)
    contact = CAPWATCH::MemberContact.create!(capid: member.capid, record_type: "Email")
    person = Person.create!(capwatch_member: member, local_name: "Local name")

    assert_equal "001", person.capid
    assert_equal person, member.reload.person
    assert_equal "Alex Smith", person.full_name
    assert_equal "Capt Alex Smith", person.display_name
    assert_equal organization, person.organization
    assert_equal contact, person.contacts.sole
    member.update!(rank: "Maj")
    assert_equal "Maj", person.reload.rank
    assert_equal "Maj Alex Smith", person.display_name
    member.update!(rank: " ")
    assert_equal "Alex Smith", person.reload.display_name
    assert_not Person.new(capid: " 001 ").valid?
  end

  test "people without a CAPID can have local names and no login" do
    person = Person.create!(local_name: "Guest", capid: " ")
    assert_nil person.capid
    assert_nil person.user
    assert_nil person.rank
    assert_equal "Guest", person.full_name
    assert_equal "Guest", person.display_name
    assert Person.new(local_name: "Another guest").valid?
    assert_not Person.new.valid?
  end

  test "one Devise account per person" do
    person = Person.create!(local_name: "Guest")
    users(:one).update!(person: person)
    assert_equal users(:one), person.user
    assert_not users(:two).update(person: person)
    assert_not person.destroy
  end
end
