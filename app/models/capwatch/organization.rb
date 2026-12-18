module CAPWATCH
  class Organization < Record
    self.table_name = "capwatch_organizations"

    has_many :members, foreign_key: :orgid, primary_key: :orgid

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
