require "test_helper"

class FederationMappingTest < ActiveSupport::TestCase
  test "Google issuer aliases resolve one identity, independent of email" do
    person = Person.create!(local_name: "Alex")
    identity = person.federation_mappings.create!(issuer: "accounts.google.com", subject: "001234")
    assert_nil User.find_by_federation(issuer: identity.issuer, subject: identity.subject)

    users(:one).update!(person: person)
    assert_equal FederationMapping::GOOGLE_ISSUER, identity.reload.issuer
    assert_equal identity, users(:one).federation_mappings.sole
    assert_equal users(:one), User.find_by_federation(issuer: "accounts.google.com", subject: "001234")
    assert_nil User.find_by_federation(issuer: identity.issuer, subject: users(:one).email)
    assert_nil User.find_by_federation(issuer: identity.issuer, subject: [ "001234" ])
    assert_not Person.create!(local_name: "Other").federation_mappings.build(
      issuer: FederationMapping::GOOGLE_ISSUER, subject: "001234").valid?
  end

  test "returning to the roster does not bypass a Devise lock" do
    person = Person.create!(capid: "123")
    user = users(:one)
    user.update!(person: person, locked_at: Time.current)
    identity = { issuer: FederationMapping::GOOGLE_ISSUER, subject: "locked" }
    person.federation_mappings.create!(identity)

    CAPWATCH::Member.create!(capid: person.capid)
    refute user.active_for_authentication?
    assert_nil User.find_by_federation(**identity)
  end

  test "a subject is case sensitive and unique within its issuer" do
    first = Person.create!(local_name: "First")
    second = Person.create!(local_name: "Second")
    mapping = first.federation_mappings.create!(issuer: "https://one.example", subject: "Abc")
    second.federation_mappings.create!(issuer: "https://two.example", subject: "Abc")
    second.federation_mappings.create!(issuer: "https://one.example", subject: "abc")

    assert_raises(ActiveRecord::ReadonlyAttributeError) { mapping.update!(person_id: second.id) }
    assert_not first.destroy
    assert_equal 3, FederationMapping.count
    assert_equal "create", mapping.versions.sole.event
  end
end
