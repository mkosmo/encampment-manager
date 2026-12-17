module CAPWATCH
  class TableImport
    # Avoid collisions with Rails' id, STI type and Ruby class.
    ALIASES = { "id" => "source_id", "type" => "record_type", "class" => "classification",
      "model" => "source_model", "cap_id" => "vehicle_cap_id" }.freeze
    IDENTITIES = { Member => "capid", Organization => "orgid" }.freeze

    def initialize(model)
      @model = model
      @identity = IDENTITIES[model]
      @columns = model.columns.reject { |column| column.name == "id" }
      @table = model.quoted_table_name
    end

    def load!(csv)
      headers = csv.shift
      raise ArgumentError, "Missing headers for #{@table}" if headers.blank?

      columns = headers.map { |header| column_for(header.to_s.strip.downcase) }
      raise ArgumentError, "Duplicate columns in #{@table}" unless columns.uniq.size == columns.size

      key_index = columns.index { |column| column.name == @identity } if @identity
      raise ArgumentError, "Missing #{@identity}" if @identity && !key_index

      @model.connection_pool.with_connection do |connection|
        target = @identity ? stage(connection) : @table
        @model.delete_all unless @identity
        names = columns.map { |column| connection.quote_column_name(column.name) }
        typed = columns.each_index.reject { |i| %i[string text].include?(columns[i].type) }
        count = 0
        pg = connection.raw_connection
        pg.copy_data("COPY #{target} (#{names.join(", ")}) FROM STDIN", PG::TextEncoder::CopyRow.new) do
          csv.each do |row|
            raise ArgumentError, "Invalid row width in #{@table}" unless row.size == columns.size
            raise ArgumentError, "Missing #{@identity}" if key_index && row[key_index].blank?

            typed.each { |i| row[i] = nil if row[i].blank? }
            pg.put_copy_data(row)
            count += 1
          end
        end
        @identity ? merge!(connection, target) : count
      end
    end

    private
      def column_for(header)
        name = ALIASES.fetch(header, header).delete("_")
        @columns.find { |column| column.name.delete("_") == name } ||
          raise(ArgumentError, "Unmapped column in #{@table}: #{header}")
      end

      def stage(connection)
        name = connection.quote_table_name("incoming_#{@model.table_name}")
        connection.execute("CREATE TEMP TABLE #{name} ON COMMIT DROP AS SELECT * FROM #{@table} WITH NO DATA")
        name
      end

      # Reuse UUIDs for people and units that are still in the current export.
      def merge!(connection, source)
        names = @columns.map { |column| connection.quote_column_name(column.name) }
        key = connection.quote_column_name(@identity)
        updates = (names - [ key ]).map { |name| "#{name} = EXCLUDED.#{name}" }
        # Exports may repeat identical rows. Conflicting values for one key must fail.
        result = connection.execute(<<~SQL)
          INSERT INTO #{@table} (#{names.join(", ")})
          SELECT DISTINCT #{names.join(", ")} FROM #{source}
          ON CONFLICT (#{key}) DO UPDATE SET #{updates.join(", ")}
        SQL
        connection.execute("DELETE FROM #{@table} WHERE #{key} NOT IN (SELECT #{key} FROM #{source})")
        connection.execute("DROP TABLE #{source}")
        result.cmd_tuples
      end
  end
end
