module CAPWATCH
  class Member < Record
    self.table_name = "capwatch_members"

    has_one :person, class_name: "::Person", primary_key: :capid, foreign_key: :capid, inverse_of: :capwatch_member
    belongs_to :organization, foreign_key: :orgid, primary_key: :orgid, optional: true
    has_many :contacts, class_name: "CAPWATCH::MemberContact", foreign_key: :capid, primary_key: :capid
    has_many :duty_positions, foreign_key: :capid, primary_key: :capid
    has_many :cadet_activities, foreign_key: :capid, primary_key: :capid

    def full_name
      [ name_first, name_last ].compact.join(" ")
    end
  end
end
