require "test_helper"
require "zip"
require "net/http"

class CapwatchTest < ActiveSupport::TestCase
  # Exercise real versioning callbacks without enabling them on production models.
  class AuditedSnapshot < CAPWATCH::Snapshot
    has_paper_trail
  end

  test "imports bypass PaperTrail and association tracking and restore the caller's state" do
    PaperTrail.request(enabled: true) do
      assert_no_difference [ "PaperTrail::Version.count", "PaperTrail::VersionAssociation.count" ] do
        AuditedSnapshot.replace!(archive)
        AuditedSnapshot.replace!(archive("002,12,Jamie,Smith"))
      end
      assert PaperTrail.request.enabled?
      assert_raises(ArgumentError) { AuditedSnapshot.replace!(archive("bad")) }
      assert PaperTrail.request.enabled?
      assert_difference "PaperTrail::Version.count", 1 do
        AuditedSnapshot.sole.update!(downloaded_at: Time.current)
      end
    end

    PaperTrail.request(enabled: false) do
      AuditedSnapshot.replace!(archive)
      refute PaperTrail.request.enabled?
    end
  end

  test "a refresh retires local names by exact CAPID without auditing or replacing people" do
    visitor = Person.create!(capid: "001", local_name: "Old name", local_rank: "Capt",
      local_unit: "Visiting wing", local_created_by: users(:one))
    outside = Person.create!(capid: "1", local_name: "Outside")
    guest = Person.create!(local_name: "Guest")

    assert_raises(ArgumentError) { CAPWATCH::Snapshot.replace!(archive("bad")) }
    assert_equal "Old name", visitor.reload.local_name
    PaperTrail.request(enabled: true) do
      assert_no_difference [ "Person.count", "PaperTrail::Version.count", "PaperTrail::VersionAssociation.count" ] do
        CAPWATCH::Snapshot.replace!(archive)
      end
    end
    assert_nil visitor.reload.local_name
    assert_equal "Alex Smith, Jr", visitor.full_name
    assert_equal users(:one), visitor.local_created_by
    assert_equal "Capt", visitor.local_rank
    assert_equal "Visiting wing", visitor.local_unit
    assert_predicate visitor, :valid?
    assert_equal "Outside", outside.reload.local_name
    assert_equal "Guest", guest.reload.local_name

    CAPWATCH::Snapshot.replace!(archive("002,12,Other,Member"))
    assert_nil visitor.reload.full_name
    assert_predicate visitor, :valid?
    refute visitor.valid?(:local_profile)
  end

  test "PostgreSQL generates UUIDs for settings, snapshots and bulk imported records" do
    setting = Setting.put("capwatch.enabled", false)
    snapshot = CAPWATCH::Snapshot.replace!(archive)
    [ setting, snapshot, CAPWATCH::MemberContact.first! ].each do |record|
      assert_equal :uuid, record.class.type_for_attribute("id").type
      assert_predicate record.id, :present?
    end
  end

  test "load replaces the snapshot and preserves source columns and leading zeros" do
    bytes = archive
    Tempfile.create("capwatch") do |file|
      file.binmode
      file.write(bytes)
      file.close
      CAPWATCH::LoadJob.perform_now(file.path)
    end
    CAPWATCH::Snapshot.replace!(bytes)
    assert_equal bytes, CAPWATCH::Snapshot.sole.archive
    assert_equal 1, CAPWATCH::MemberContact.count
    member = CAPWATCH::Member.sole
    assert_equal "001", member.capid
    assert_equal "Alex Smith, Jr", member.full_name
    assert_equal "Unit A", member.organization.name
    assert_equal member, member.organization.members.sole
    assert_equal "Email", member.contacts.sole.record_type
  end

  test "member and organization UUIDs survive a refresh while values change" do
    CAPWATCH::Snapshot.replace!(archive)
    member = CAPWATCH::Member.sole
    org = member.organization
    CAPWATCH::Snapshot.replace!(archive("001,12,Jamie,Smith"))
    assert_equal "Jamie", member.reload.name_first
    assert_equal org.id, member.organization.id
    CAPWATCH::Snapshot.replace!(archive("002,77,Another,Member"))
    assert_nil CAPWATCH::Member.find_by(id: member.id)
    assert_nil CAPWATCH::Member.sole.organization
  end

  test "local identity survives a member disappearing and returning" do
    CAPWATCH::Snapshot.replace!(archive)
    person = Person.create!(capwatch_member: CAPWATCH::Member.sole)
    users(:one).update!(person: person)
    identity = person.federation_mappings.create!(issuer: FederationMapping::GOOGLE_ISSUER, subject: "123")
    user = users(:one)
    assert user.active_for_authentication?
    assert_raises(ArgumentError) { CAPWATCH::Snapshot.replace!(archive("bad")) }
    assert user.reload.active_for_authentication?
    assert_no_difference "PaperTrail::Version.count" do
      CAPWATCH::Snapshot.replace!(archive("002,12,Other,Member"))
      assert_nil person.reload.capwatch_member
      refute user.active_for_authentication?
      assert_equal :membership_unavailable, user.inactive_message
      assert_nil User.find_by_federation(issuer: identity.issuer, subject: identity.subject)
      CAPWATCH::Snapshot.replace!(archive("001,12,Jamie,Smith"))
    end
    assert user.active_for_authentication?
    assert_equal user, User.find_by_federation(issuer: identity.issuer, subject: identity.subject)
    assert_equal "Jamie Smith", person.reload.full_name
    assert_equal identity, person.federation_mappings.sole
  end

  test "identical member rows collapse but conflicting versions abort the refresh" do
    row = "001,12,Alex,Smith"
    snapshot = CAPWATCH::Snapshot.replace!(archive("#{row}\r\n#{row}"))
    assert_equal 1, snapshot.counts.fetch("member")
    original = CAPWATCH::Member.sole
    assert_raises(ActiveRecord::StatementInvalid) do
      CAPWATCH::Snapshot.replace!(archive("#{row}\r\n001,12,Jamie,Smith"))
    end
    assert_equal original, CAPWATCH::Member.sole
  end

  test "CAPWATCH tables use UUIDs and indexed source identifiers without foreign keys" do
    models = CAPWATCH::Datasets::MODELS.values
    assert_equal 62, models.map(&:table_name).uniq.size
    CAPWATCH::Record.connection_pool.with_connection do |connection|
      models.each do |model|
        assert_equal :uuid, model.type_for_attribute("id").type, model.name
        assert_empty connection.foreign_keys(model.table_name)
        indexed = connection.indexes(model.table_name).map { |index| index.columns.first }
        model.column_names.grep(/(capid|orgid)\z/).each do |name|
          assert_includes indexed, name, model.name
        end
      end
    end
  end

  test "failed replacement rolls back earlier files" do
    CAPWATCH::Snapshot.replace!(archive)
    assert_raises(ArgumentError) { CAPWATCH::Snapshot.replace!(archive("bad")) }
    assert_equal "001", CAPWATCH::Member.sole.capid
    assert_equal 1, CAPWATCH::MemberContact.count
  end

  test "disabled sync skips credential lookup unless forced" do
    CAPWATCH::SyncJob.perform_now
    assert_empty CAPWATCH::Snapshot.all
    assert_raises(ActiveRecord::RecordNotFound) { CAPWATCH::SyncJob.new.perform(force: true) }
  end

  test "an enabled sync attempts download even immediately after a successful sync" do
    Setting.put("capwatch.enabled", true)
    CAPWATCH::Snapshot.replace!(archive, downloaded_at: Time.current)
    # No credentials are configured, so reaching the downloader raises.
    assert_raises(ActiveRecord::RecordNotFound) { CAPWATCH::SyncJob.new.perform }
  end

  test "the secret flag only accepts booleans and does not control encryption" do
    setting = Setting.put("custom.setting", "synthetic-value").reload
    refute setting.secret?
    refute_includes setting.value_before_type_cast, "synthetic-value"
    assert_raises(ArgumentError) { Setting.put(setting.key, "replacement", secret: "false") }
    assert_equal "synthetic-value", setting.reload.value
  end

  test "secrets are encrypted and filtered" do
    setting = Setting.put("capwatch.password", "synthetic-password", secret: true).reload
    assert_equal "synthetic-password", setting.value
    refute_includes setting.value_before_type_cast, "synthetic-password"
    refute_includes setting.to_json, "synthetic-password"
    refute_includes setting.inspect, "synthetic-password"
  end

  test "download uses the configured scope and basic authentication" do
    Setting.put("capwatch.username", "demo", secret: true)
    Setting.put("capwatch.password", "example", secret: true)
    client = Object.new
    request = nil
    response = Net::HTTPOK.new("1.1", "200", "OK")
    def response.read_body
      yield "part1"
      yield "part2"
    end
    connection = nil
    client.define_singleton_method(:start) do |host, port, **options, &block|
      connection = [ host, port, options ]
      block.call(self)
    end
    client.define_singleton_method(:request) do |req, &block|
      request = req
      block.call(response)
    end

    assert_equal "part1part2", CAPWATCH::Download.call(client: client)
    assert_equal [ "www.capnhq.gov", 443 ], connection.first(2)
    assert_equal true, connection.last[:use_ssl]
    assert_equal :TLS1_2, connection.last[:min_version]
    assert_equal 600, connection.last[:read_timeout]
    assert_equal "GET", request.method
    assert_equal "/CAP.CapWatchAPI.Web/api/cw?ORGID=362&unitOnly=0", request.path

    Setting.put("capwatch.orgid", 123)
    Setting.put("capwatch.unitonly", 1)
    CAPWATCH::Download.call(client: client)
    assert_equal "/CAP.CapWatchAPI.Web/api/cw?ORGID=123&unitOnly=1", request.path
    assert_equal "Basic #{Base64.strict_encode64("demo:example")}", request["Authorization"]
  end

  private
    def archive(member = '001,12,Alex,"Smith, Jr"')
      Zip::OutputStream.write_buffer do |zip|
        zip.put_next_entry("Organization.txt")
        zip.write("ORGID,Name\r\n12,Unit A\r\n")
        zip.put_next_entry("Member.txt")
        zip.write("CAPID,ORGID,NameFirst,NameLast\r\n#{member}\r\n")
        zip.put_next_entry("MbrContact.txt")
        zip.write("CAPID,Type\r\n001,Email\r\n")
      end.string
    end
end
