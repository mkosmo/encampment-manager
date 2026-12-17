require "zip"
require "csv"

module CAPWATCH
  class Archive
    MAX_BYTES = 100.megabytes

    def initialize(bytes)
      raise ArgumentError, "Invalid CAPWATCH archive size" unless bytes.bytesize.between?(1, MAX_BYTES)

      @bytes = bytes
      @remaining = 512.megabytes
    end

    def load!
      Record.connection_pool.with_connection do |connection|
        connection.execute("SET LOCAL DateStyle TO 'ISO, MDY'")
      end
      counts = {}
      Zip::File.open_buffer(StringIO.new(@bytes)) do |zip|
        zip.each do |entry|
          next unless entry.file? && entry.name.match?(/\.(txt|csv)\z/i)

          dataset = File.basename(entry.name, ".*").downcase
          raise ArgumentError, "Duplicate CAPWATCH dataset" if counts.key?(dataset)

          counts[dataset] = import(entry, dataset)
        end
      end
      raise ArgumentError, "Missing CAPWATCH members" unless counts.fetch("member", 0).positive?

      raise ArgumentError, "Missing CAPWATCH organizations" unless counts.fetch("organization", 0).positive?

      Datasets::MODELS.except(*counts.keys).each_value(&:delete_all)
      counts
    end

    private
      def import(entry, dataset)
        raise ArgumentError, "CAPWATCH file too large" if entry.size > @remaining

        @remaining -= entry.size
        data = entry.get_input_stream { |io| io.read(entry.size + 1) }.to_s.b
        unless data.bytesize == entry.size && Zlib.crc32(data) == entry.crc
          raise ArgumentError, "Corrupt CAPWATCH file"
        end
        data.force_encoding("UTF-8")
        data = data.force_encoding("Windows-1252").encode("UTF-8") unless data.valid_encoding?
        csv = CSV.new(data.delete_prefix("\uFEFF"), skip_blanks: true)
        model = Datasets::MODELS.fetch(dataset) { raise ArgumentError, "Unknown CAPWATCH dataset: #{dataset}" }
        TableImport.new(model).load!(csv)
      end
  end
end
