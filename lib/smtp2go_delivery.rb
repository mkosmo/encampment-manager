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
    raise DeliveryError, "SMTP2GO HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

    # A 200 can include per-recipient failures. Never log the response body.
    payload = JSON.parse(response.body.to_s)
    data = payload["data"] if payload.is_a?(Hash)
    unless data.is_a?(Hash) && data["succeeded"] == mail.destinations.size &&
           data["failed"] == 0 && data["failures"].blank? && data["error"].blank?
      raise DeliveryError, "SMTP2GO did not accept all recipients"
    end
    response
  rescue JSON::ParserError
    raise DeliveryError, "Invalid SMTP2GO response", cause: nil
  end

  private
    def transmit(request)
      Net::HTTP.start(ENDPOINT.host, ENDPOINT.port, use_ssl: true, open_timeout: 10,
        read_timeout: 15, write_timeout: 15) { |http| http.request(request) }
    end
end
