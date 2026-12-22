class Attendee < ApplicationRecord
  has_paper_trail
  self.filter_attributes += %i[name capid location]
  belongs_to :event
  belongs_to :sign_in_approved_by, class_name: "User", optional: true
  validates :sign_in_approval_reason, presence: true, length: { maximum: 150 }, if: :sign_in_approved_by_id?
  belongs_to :person
  belongs_to :arrival_window, optional: true
  belongs_to :arrived_window, class_name: "ArrivalWindow", optional: true
  normalizes :late_note, with: ->(value) { value.strip.presence }
  validates :late_note, length: { maximum: 120 }
  validate :windows_belong_to_event
  has_many :movements, class_name: "AttendeeMovement", dependent: :restrict_with_error
  has_many :attendance_entries, dependent: :restrict_with_error

  STATUSES = {
    "expected" => "Not yet arrived", "arrived" => "At Drop Off",
    "present" => "Signed In", "away" => "Temporarily Out", "departed" => "Signed Out",
    "absent" => "No Show"
  }.freeze
  ACTIVE = %w[arrived transit present].freeze
  validates :name, :assignment, presence: true
  validates :status, inclusion: { in: STATUSES.keys }, if: :will_save_change_to_status?

  def to_param
    persisted? ? person.capid.presence || super : nil
  end

  # Match the live CAPID used by the scanner, not the original roster snapshot.
  def self.find_by_url!(identifier)
    if identifier.match?(/\A[0-9]+\z/)
      joins(:person).find_by!(people: { capid: identifier })
    else
      find(identifier)
    end
  end

  # Legacy shuttle arrivals still need to be counted and signed in.
  def report_status
    status == "transit" ? "arrived" : status
  end

  def status_label
    STATUSES.fetch(report_status)
  end

  def equipment_issues
    event.equipment_issues.where(person_id: person_id)
  end

  def overdue?
    return_due_at.present? && return_due_at <= Time.current
  end

  def arrival_warning(window)
    return unless window && %w[expected absent].include?(status)
    return if arrival_window_id == window.id

    expected = arrival_window ? "Expected during #{arrival_window.name}" : "No assigned window"
    "#{expected}. Current window is #{window.name}. Arrival is allowed and will be logged."
  end

  def not_signed_in_yet?
    %w[expected arrived].include?(report_status)
  end

  def awaiting_sign_in?
    not_signed_in_yet? || status == "absent"
  end

  def can_preapprove_sign_in?
    !event.accountability_closed? && %w[expected absent departed].include?(status)
  end

  def sign_in_exception
    return if event.accountability_closed? || event.accountability_phase == "preparation"
    return "Return after final sign-out" if status == "departed"
    "Sign-in outside in-processing" if %w[expected absent].include?(status) && !event.in_processing?
  end

  def actions
    no_show = not_signed_in_yet? && signed_in_at.nil?
    if event.accountability_closed? || event.accountability_phase == "preparation"
      return no_show ? %w[no_show] : []
    end

    options = case report_status
    when "expected", "absent" then event.in_processing? ? %w[drop_off] : []
    when "arrived" then %w[relocate sign_out]
    when "present" then %w[relocate leave sign_out]
    when "away" then %w[return]
    else []
    end
    options << "no_show" if no_show
    options.unshift("sign_in") if awaiting_sign_in? && (event.in_processing? || report_status == "arrived")
    options
  end

  private
    def windows_belong_to_event
      [ arrival_window, arrived_window ].compact.each do |window|
        errors.add(:arrival_window, "must belong to this event") unless window.event_id == event_id
      end
    end
end
