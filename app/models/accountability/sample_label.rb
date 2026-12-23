class Accountability::SampleLabel
  CAPID = "123456".freeze

  def capid = CAPID
  def category = %w[TEST PRINT]
  def name = "Sample, Alex"
  def title = "Printer calibration only"
  def warning = nil
  def organization_paths = [ "Example Flight, Sample Squadron" ]
  def building_name = "A"
  def room_name = "101"
  def roommates = []
  def apparel_labels = {}
  def shirt_size = "M"
end
