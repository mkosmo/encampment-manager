require "net/http"

module CAPWATCH
  class Download
    def self.call(client: Net::HTTP)
      uri = URI("https://www.capnhq.gov/CAP.CapWatchAPI.Web/api/cw")
      org = Integer(Setting.fetch("capwatch.orgid", "362"), 10)
      unit = Setting.fetch("capwatch.unitonly", "0")
      raise ArgumentError, "Invalid CAPWATCH scope" unless org.positive? && %w[0 1].include?(unit)

      uri.query = URI.encode_www_form(ORGID: org, unitOnly: unit)
      request = Net::HTTP::Get.new(uri)
      request.basic_auth(*%w[username password].map { |name| Setting.find_by!(key: "capwatch.#{name}", secret: true).value })

      bytes = +"".b
      client.start(uri.host, uri.port, use_ssl: true, min_version: :TLS1_2, open_timeout: 10, read_timeout: 600) do |http|
        http.request(request) do |response|
          raise IOError, "CAPWATCH HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

          response.read_body do |chunk|
            raise IOError, "CAPWATCH download too large" if bytes.bytesize + chunk.bytesize > Archive::MAX_BYTES

            bytes << chunk
          end
        end
      end
      bytes
    end
  end
end
