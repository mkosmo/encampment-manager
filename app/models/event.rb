class Event < ApplicationRecord
  extend FriendlyId
  friendly_id :url_name, use: :history

  has_paper_trail
  has_rich_text :description

  validates :forecast_days_before, :forecast_days_after, numericality: { only_integer: true, in: 0..14 }
  normalizes :metar_station, with: ->(value) { value.strip.upcase.presence }
  validates :metar_station, format: { with: /\A[A-Z][A-Z0-9]{3}\z/, message: "must be a four-character ICAO identifier" }, allow_nil: true
  validates :weather_latitude, numericality: { in: -90..90 }, allow_nil: true
  validates :weather_longitude, numericality: { in: -180..180 }, allow_nil: true
  validate do
    if weather_latitude.present? || weather_longitude.present?
      errors.add(:base, "Enter both latitude and longitude.") unless weather_latitude && weather_longitude
      errors.add(:base, "Select a METAR station for this location.") unless metar_station
    end
  end

  BARCODE_TYPES = {
    "Code 93" => "code93", "Code 39" => "code39", "Data Matrix" => "datamatrix",
    "QR" => "qrcode", "Code 128" => "code128"
  }.freeze
  LABELS = { checklist: "Sign-in checklist", luggage: "Luggage tag" }.freeze
  BARCODE_OPTIONS = {
    barcode_type: BARCODE_TYPES.values,
    matrix_version: %w[auto 12x12 14x14 16x16 18x18],
    qr_level: %w[L M Q H],
    square_mm: (12..20).to_a,
    bar_width_mm: (36..54).step(2).to_a,
    bar_height_mm: (8..15).to_a
  }.freeze
  BARCODE_FIELDS = LABELS.keys.flat_map do |kind|
    BARCODE_OPTIONS.map do |option, choices|
      field = :"#{kind}_#{option}"
      validates field, inclusion: { in: choices }
      field
    end
  end.freeze

  def barcode_settings(kind)
    BARCODE_OPTIONS.keys.index_with { |option| self["#{kind}_#{option}"] }
  end

  belongs_to :activity_director, class_name: "Person", optional: true
  validates :activity_director, presence: { message: "must be a CAPWATCH member or a local person" }
  has_many :event_departments, dependent: :destroy
  has_many :event_permission_groups, dependent: :destroy
  has_many :event_permission_group_memberships, through: :event_permission_groups, source: :memberships
  has_many :event_permission_grants, dependent: :destroy
  has_many :event_permission_sets, dependent: :destroy
  after_create { EventPermissionSet.install_defaults!(self) }

  has_many :member_notes, dependent: :restrict_with_error
  has_many :equipment_issues, dependent: :restrict_with_error
  has_many :arrival_windows, dependent: :restrict_with_error
  has_many :attendees, dependent: :restrict_with_error
  TRAINING_MODES = { "all" => "All students", "organization" => "Per organization" }.freeze
  validates :training_mode, :published_training_mode, inclusion: { in: TRAINING_MODES.keys }
  validate :training_audiences, if: :will_save_change_to_training_mode?

  def training_audiences
    if training_mode == "all" && training_sessions.where(published: false).where.not(event_organization_id: nil).exists?
      errors.add(:training_mode, "requires reassigning or removing organization-specific draft sessions first.")
    end
  end

  belongs_to :training_edition, optional: true
  has_many :training_sessions, dependent: :destroy
  has_many :scheduled_meals, dependent: :restrict_with_error
  validates :meal_time_zone, inclusion: { in: ActiveSupport::TimeZone.all.map(&:name) }
  validate do
    %i[meal_names meal_locations].each do |field|
      errors.add(field, "must be at most 100 characters per line") if self[field].any? { |value| value.length > 100 }
    end
  end
  has_many :meals, dependent: :restrict_with_error
  has_many :attendance_checks, dependent: :restrict_with_error
  has_many :students, dependent: :restrict_with_error
  has_many :event_organizations, dependent: :restrict_with_error
  has_many :room_keys, dependent: :restrict_with_error
  has_many :room_key_losses, dependent: :restrict_with_error
  has_many :bed_exemptions, dependent: :restrict_with_error
  has_many :room_key_loans, dependent: :restrict_with_error
  has_many :dorm_buildings, dependent: :restrict_with_error
  has_many :dorm_rooms, through: :dorm_buildings
  has_many :dorm_beds, dependent: :restrict_with_error
  has_many :apparel_exclusions, dependent: :destroy
  has_many :staff_contacts, dependent: :destroy
  has_many :staff_shirt_sizes, dependent: :destroy
  has_many :staff_assignments, dependent: :restrict_with_error
  belongs_to :organization, class_name: "CAPWATCH::Organization", foreign_key: :orgid, primary_key: :orgid
  has_many :role_assignments, dependent: :restrict_with_error

  ACCOUNTABILITY_PHASES = {
    "preparation" => "Preparation", "in_processing" => "In-processing open",
    "active" => "Active", "out_processing" => "Out-processing", "closed" => "Accountability closed"
  }.freeze
  validates :accountability_phase, inclusion: { in: ACCOUNTABILITY_PHASES.keys }

  class ShirtSizeLockError < StandardError; end

  def shirt_sizes_locked?
    shirt_sizes_locked_at.present?
  end

  def lock_shirt_sizes!
    with_lock do
      yield if block_given?
      next if shirt_sizes_locked? || !students.exists?

      students.where(shirt_size_override: nil).includes(:event_organization).find_each do |student|
        size = Student.standard_shirt_size(student.shirt_size)
        student.update!(shirt_size_override: size) if size
      end
      update!(shirt_sizes_locked_at: Time.current)
      # A worker with stale column metadata may omit the timestamp from its UPDATE.
      raise ShirtSizeLockError unless reload.shirt_sizes_locked?
    end
  end

  def arrival_revision(people = nil)
    window = current_arrival_window
    scope = window ? window.attendees : attendees
    rows = people ? people.map { |person| [ person.id, person.lock_version ] } : scope.pluck(:id, :lock_version)
    Digest::SHA256.hexdigest([ updated_at, window&.id, rows.sort ].to_json)
  end

  def current_arrival_window
    arrival_windows.open_now.first
  end

  def in_processing?
    accountability_phase == "in_processing"
  end

  def accountability_closed?
    accountability_phase == "closed"
  end

  DESCRIPTION_TAGS = %w[div p br strong b em i del s strike h1 blockquote pre code ol ul li a].freeze

  normalizes :name, :registration_zone_url, with: ->(value) { value.strip.presence }
  before_validation :sanitize_description, if: -> { rich_text_description&.body_changed? }

  validates :name, :organization, presence: true
  validates :start_date, presence: true, if: :end_date?
  validates :end_date, presence: true, if: :start_date?
  validates :end_date, comparison: { greater_than_or_equal_to: :start_date }, if: :start_date?, allow_nil: true
  validate :valid_registration_zone_url, if: :registration_zone_url?

  normalizes :custom_slug, with: ->(value) { value.strip.presence&.parameterize }
  validates :custom_slug, length: { in: 1..100 }, allow_nil: true
  validate :available_custom_slug

  def should_generate_new_friendly_id?
    new_record? || will_save_change_to_custom_slug? || (custom_slug.nil? && will_save_change_to_name?)
  end

  def url_name
    base = custom_slug.presence || name.to_s.parameterize.first(100).delete_suffix("-").presence || "event"
    if %w[new edit].include?(base) || base.match?(/\A[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/)
      "event-#{base}"
    else
      base
    end
  end

  def resolve_friendly_id_conflict(candidates)
    base = candidates.first
    (2..).each do |number|
      candidate = "#{base}-#{number}"
      return candidate if slug_generator.available?(candidate)
    end
  end

  def activity_director_identifier
    @activity_director_identifier || activity_director&.capid || activity_director_id
  end

  def activity_director_identifier=(value)
    return if activity_director && value.present? && value.to_s.strip == (activity_director.capid || activity_director_id)

    @activity_director_identifier = value.to_s.strip
    self.activity_director = Person.for_staff(value)
  end

  def host_name
    organization&.display_name || "ORGID #{orgid}"
  end

  private
    def available_custom_slug
      if custom_slug.present? && custom_slug != slug
        errors.add(:custom_slug, "is reserved or already in use. Choose another or leave it blank.")
      end
    end

    # UUID primary keys cannot identify the most recent FriendlyId history row by sorting IDs.
    def history_is_up_to_date?
      slugs.exists?(slug: slug)
    end

    # Keep uploaded files and embedded records out of this text-only editor.
    def sanitize_description
      html = rich_text_description.body&.to_html
      rich_text_description.body = Rails::HTML5::SafeListSanitizer.new.sanitize(
        html, tags: DESCRIPTION_TAGS, attributes: %w[href]
      )
    end

    def valid_registration_zone_url
      uri = URI.parse(registration_zone_url)
      return if uri.is_a?(URI::HTTPS) && uri.host.present? && uri.userinfo.nil?

      errors.add(:registration_zone_url, "must be an HTTPS link")
    rescue URI::InvalidURIError
      errors.add(:registration_zone_url, "must be an HTTPS link")
    end
end
