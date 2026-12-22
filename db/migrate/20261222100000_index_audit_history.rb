class IndexAuditHistory < ActiveRecord::Migration[8.2]
  def up
    add_column :versions, :audit_orgid, :string
    add_index :versions, [ :created_at, :id ]
    add_index :versions, :audit_orgid, where: "audit_orgid IS NOT NULL"

    # Organization roles are immutable. Their CAPWATCH orgid is not a UUID
    # and is therefore absent from PaperTrail's association table.
    PaperTrail::Version.reset_column_information
    PaperTrail::Version.where(item_type: "RoleAssignment").find_each do |version|
      orgid = Array(version.changeset&.fetch("orgid", nil)).compact.first
      version.update_columns(audit_orgid: orgid) if orgid.present?
    end
  end

  def down
    remove_index :versions, [ :created_at, :id ]
    remove_column :versions, :audit_orgid
  end
end
