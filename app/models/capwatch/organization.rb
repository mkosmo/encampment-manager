module CAPWATCH
  class Organization < Record
    self.table_name = "capwatch_organizations"

    has_many :members, foreign_key: :orgid, primary_key: :orgid
  end
end
