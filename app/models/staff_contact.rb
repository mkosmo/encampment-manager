class StaffContact < ApplicationRecord
  include DirectoryContact
  belongs_to :event
end
