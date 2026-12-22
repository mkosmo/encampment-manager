require "csv"

class TrainingEdition < ApplicationRecord
  has_paper_trail
  BASELINE = "CAPP 60-70 · February 2026"
  BLOCKS = { "L" => "Leadership", "A" => "Aerospace/STEM", "F" => "Fitness", "C" => "Character" }.freeze
  RULES = { "once" => "Required", "daily" => "Daily", "optional" => "Optional", "minimum" => "Daily minimum",
    "staff" => "Staff required", "staff_minimum" => "Staff daily minimum", "staff_optional" => "Staff optional" }.freeze
  normalizes :name, with: ->(value) { value.strip }
  validates :name, presence: true, uniqueness: true, length: { maximum: 100 }
  validates :graduation_hours, numericality: { only_integer: true, greater_than: 0 }
  validate :check_catalog

  def self.baseline
    find_or_create_by!(name: BASELINE) do |edition|
      edition.minimums = { "L" => 1200, "A" => 600, "F" => 480, "C" => 240, "total" => 2520 }
      edition.lessons = CSV.read(Rails.root.join("config/capp_60_70_2026.csv"), headers: true).map(&:to_h)
    end
  end

  def readonly? = persisted?

  def catalog
    @catalog ||= lessons.index_by { |lesson| lesson["code"] }
  end

  private
    def check_catalog
      (BLOCKS.keys + [ "total" ]).each do |key|
        errors.add(:base, "Enter minutes for #{key}") unless minimums[key].to_s.match?(/\A\d{1,5}\z/)
      end
      if lessons.empty? || lessons.pluck("code").uniq.size != lessons.size
        errors.add(:base, "Provide a nonempty catalog with unique codes.")
      end
      lessons.each do |row|
        code, block, rule = row.values_at("code", "block", "rule")
        valid = code.to_s.match?(/\A[A-Z0-9_-]{1,16}\z/) && (BLOCKS.key?(block) || block == "X") && RULES.key?(rule)
        valid &&= row["title"].present? && row["category"].present?
        valid &&= %w[minutes maximum].all? { |k| row[k].blank? || row[k].to_s.match?(/\A[1-9]\d{0,3}\z/) }
        valid &&= row["maximum"].blank? || row["maximum"].to_i >= row["minutes"].to_i
        valid &&= row["minutes"].present? if rule.to_s.end_with?("minimum")
        errors.add(:base, "Check the code, category, duration and rule for #{code.presence || 'the new lesson'}.") unless valid
      end
    end
end
