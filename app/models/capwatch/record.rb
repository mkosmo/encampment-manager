module CAPWATCH
  class Record < ApplicationRecord
    self.abstract_class = true
    self.filter_attributes += %i[ capid ssn dob contact name_first name_last addr1 addr2 ]
  end
end
