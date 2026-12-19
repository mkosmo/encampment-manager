require "base64"
require "json"
require "net/http"

class Smtp2goDelivery
  class DeliveryError < StandardError; end
  ENDPOINT = URI("https://api.smtp2go.com/v3/email/mime").freeze

  attr_reader :settings

  def initialize(settings = {})
    @settings = settings
  end

  def deliver!(mail)
    # The MIME endpoint derives recipients from headers. Mail strips Bcc
    # during encoding, so reject unsupported envelopes instead of losing mail.
    raise DeliveryError, "SMTP2GO MIME delivery does not support Bcc" if mail.bcc.present?
    raise DeliveryError, "SMTP2GO requires a recipient" if mail.destinations.empty?

    request = Net::HTTP::Post.new(ENDPOINT)
    request["Content-Type"] = "application/json"
    request["X-Smtp2go-Api-Key"] = ENV.fetch("SMTP2GO_API_KEY")
    request.body = JSON.generate(mime_email: Base64.strict_encode64(mail.encoded), fastaccept: false)
    response = transmit(request)
    payload = parse_payload(response)
    unless response.is_a?(Net::HTTPSuccess)
      raise DeliveryError, diagnostic("SMTP2GO HTTP #{response.code}", payload)
    end

    # A 200 can include per-recipient failures. Never log the response body.
    raise DeliveryError, "Invalid SMTP2GO response" unless payload.is_a?(Hash)

    data = payload["data"]
    unless data.is_a?(Hash) && data["succeeded"] == mail.destinations.size &&
           data["failed"] == 0 && data["failures"].blank? && data["error"].blank?
      raise DeliveryError, diagnostic("SMTP2GO did not accept all recipients", payload)
    end
    response
  end

  private
    def parse_payload(response)
      JSON.parse(response.body.to_s)
    rescue JSON::ParserError
      nil
    end

    # Provider messages and validation details can echo the submitted email.
    def diagnostic(summary, payload)
      return summary unless payload.is_a?(Hash)

      data = payload["data"].is_a?(Hash) ? payload["data"] : payload
      code = data["error_code"] || payload["error_code"]
      validation = data["field_validation_errors"] || payload["field_validation_errors"]
      field = validation["fieldname"] if validation.is_a?(Hash)
      request_id = payload["request_id"]
      details = []
      details << "code=#{code}" if code.is_a?(String) && code.match?(/\AE_ApiResponseCodes\.[A-Z0-9_]{1,80}\z/)
      details << "field=#{field}" if %w[mime_email fastaccept schedule sender from to cc bcc subject api_key].include?(field)
      details << "request_id=#{request_id}" if request_id.is_a?(String) && request_id.match?(/\A[0-9a-f-]{32,36}\z/i)
      [ summary, *details ].join(" ")
    end

    def transmit(request)
      Net::HTTP.start(ENDPOINT.host, ENDPOINT.port, use_ssl: true, open_timeout: 10,
        read_timeout: 15, write_timeout: 15) { |http| http.request(request) }
    end
end
