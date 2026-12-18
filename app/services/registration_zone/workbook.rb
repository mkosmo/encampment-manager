require "digest"
require "zip"

module RegistrationZone
  class Workbook
    class Invalid < StandardError; end

    REQUIRED = %w[RegistrantsCAPID ExperienceID EventName RegistrationID RegistrationStatus
                  NameFirst NameLast ShirtSize StaffMember Slotted SlottingPreferenceNumber SlotScore].freeze
    SLOT_FIELDS = %w[Slotted SlottingPreferenceNumber SlotScore].freeze
    attr_reader :rows, :experience_id, :event_name

    def self.read(io)
      raise Invalid, "Choose an XLSX file up to 8 MB." unless io && io.size.between?(1, 8.megabytes)

      Zip::File.open_buffer(io) do |archive|
        sheets = archive.entries.count { |entry| entry.name.match?(%r{\Axl/worksheets/[^/]+\.xml\z}) }
        raise Invalid, "Use the original single-sheet Registration Zone export." unless sheets == 1

        shared = xml(archive, "xl/sharedStrings.xml")&.xpath("//si")&.map { |item| item.xpath(".//t").map(&:text).join } || []
        sheet = xml(archive, "xl/worksheets/sheet1.xml")
        raise Invalid, "Missing registration worksheet." unless sheet

        records = sheet.xpath("/worksheet/sheetData/row").filter_map do |row|
          cells = {}
          row.xpath("./c").each do |cell|
            column = cell["r"].to_s[/\A[A-Z]+/]
            raise Invalid, "Invalid cell in row #{row['r']}." if !column || cells.key?(column) || cell.at_xpath("./f")

            value = cell.at_xpath("./v")&.text
            cells[column] = case cell["t"]
            when "s"
              raise Invalid, "Invalid shared string." unless value.to_s.match?(/\A\d+\z/)

              shared.fetch(Integer(value, 10))
            when "inlineStr" then cell.xpath("./is//t").map(&:text).join
            when "e" then raise Invalid, "Excel error in row #{row['r']}."
            else value
            end
          end
          cells if cells.values.any?(&:present?)
        end
        header = records.shift || {}
        columns = header.transform_values { |value| value.to_s.strip }
        raise Invalid, "Missing or duplicate column names." if columns.value?("") || columns.values.uniq.size != columns.size

        return new(records.map do |cells|
          raise Invalid, "Unexpected data outside the header." unless (cells.keys - columns.keys).empty?

          columns.to_h { |key, name| [ name, cells[key] ] }
        end)
      end
    rescue Zip::Error, Zlib::Error, Nokogiri::XML::SyntaxError, IndexError, ArgumentError, TypeError, EOFError
      raise Invalid, "Could not read the XLSX file. Use an unmodified Registration Zone export."
    end

    def self.xml(archive, path)
      entry = archive.find_entry(path)
      return unless entry

      limit = 16.megabytes
      raise Invalid, "Workbook is too large." if entry.size > limit
      bytes = entry.get_input_stream { |stream| stream.read(limit + 1) }
      raise Invalid, "Invalid worksheet." if bytes.blank? || bytes.bytesize > limit || bytes.include?("<!DOCTYPE")

      Nokogiri::XML(bytes) { |config| config.strict.nonet }.remove_namespaces!
    end

    def initialize(rows)
      raise Invalid, "Empty reports cannot replace the roster." if rows.empty?
      missing = REQUIRED - rows.first.keys
      raise Invalid, "Missing columns — #{missing.join(', ')}." if missing.any?
      @rows = rows
      @experience_id = rows.first["ExperienceID"].to_s.strip
      @event_name = rows.first["EventName"].to_s.strip
      @slotting = rows.any? { |row| SLOT_FIELDS.any? { |field| row[field].present? } }
      validate!
    end

    def slotting?
      @slotting
    end

    def attributes(row)
      raw = JSON.generate(row)
      {
        registration_id: row["RegistrationID"].strip,
        registration_status: row["RegistrationStatus"].to_s.strip,
        first_name: row["NameFirst"].strip, last_name: row["NameLast"].strip,
        grade: row["Rank"]&.strip.presence,
        unit: row.values_at("Region", "Wing", "Unit").map { |v| v.to_s.strip }.compact_blank.join("-").presence,
        shirt_size: Student.standard_shirt_size(row["ShirtSize"]),
        slotted: slotting? ? slotted?(row) : nil,
        registration_data: raw, registration_digest: Digest::SHA256.hexdigest(raw)
      }
    end

    private
      def slotted?(row)
        flag = row["Slotted"].to_s.strip.downcase
        return true if %w[yes true 1].include?(flag)
        return false if %w[no false 0].include?(flag)

        row["RegistrationStatus"].to_s.strip.casecmp?("Slotted")
      end

      def validate!
        capids = Set.new
        registrations = Set.new
        rows.each_with_index do |row, index|
          unless %w[RegistrantsCAPID RegistrationID ExperienceID].all? { |key| row[key].to_s.strip.match?(/\A\d+\z/) } &&
              row.values_at("EventName", "NameFirst", "NameLast", "RegistrationStatus").all?(&:present?)
            raise Invalid, "Missing or invalid registration data in row #{index + 2}."
          end
          unless row["ExperienceID"].strip == experience_id && row["EventName"].strip == event_name
            raise Invalid, "This report contains multiple events."
          end
          unless %w[no false 0].include?(row["StaffMember"].to_s.strip.downcase)
            raise Invalid, "Use a students-only report. Check row #{index + 2}."
          end
          unless capids.add?(row["RegistrantsCAPID"].strip) && registrations.add?(row["RegistrationID"].strip)
            raise Invalid, "Duplicate CAPID or registration ID in row #{index + 2}."
          end
        end
      end
  end
end
