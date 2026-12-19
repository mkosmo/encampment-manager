require "test_helper"

class Smtp2goDeliveryTest < ActiveSupport::TestCase
  class FakeDelivery < Smtp2goDelivery
    attr_accessor :response
    attr_reader :request

    private
      def transmit(request)
        @request = request
        response
      end
  end

  setup do
    @previous = ENV["SMTP2GO_API_KEY"]
    ENV["SMTP2GO_API_KEY"] = "test-only"
    @adapter = FakeDelivery.new
    @message = Mail.new do
      from "sender@example.org"
      to "member@example.org"
      subject "Invitation"
      text_part { body "Plain text" }
      html_part { content_type "text/html"; body "<b>HTML</b>" }
    end
  end

  teardown do
    ENV["SMTP2GO_API_KEY"] = @previous
  end

  test "Action Mailer registers the provider without changing the test delivery method" do
    assert_equal Smtp2goDelivery, ActionMailer::Base.delivery_methods.fetch(:smtp2go)
    assert_equal :test, AccountMailer.delivery_method
    assert_equal :test, Devise::Mailer.delivery_method
  end

  test "sends the complete MIME message and authenticates in the header" do
    @adapter.response = response({ succeeded: 1, failed: 0, failures: [] })
    @adapter.deliver!(@message)
    request = @adapter.request
    assert_equal "/v3/email/mime", request.path
    assert_equal "test-only", request["X-Smtp2go-Api-Key"]
    assert_not_includes request.body, "test-only"
    data = JSON.parse(request.body)
    assert_equal false, data.fetch("fastaccept")
    message = Mail.read_from_string(Base64.strict_decode64(data.fetch("mime_email")))
    assert_equal @message.to, message.to
    assert_equal @message.from, message.from
    assert_equal "Invitation", message.subject
    assert_equal "Plain text", message.text_part.decoded
    assert_equal "<b>HTML</b>", message.html_part.decoded
  end

  test "rejects HTTP errors, malformed responses and partial acceptance without echoing provider details" do
    @message.cc = "other@example.org"
    [ response({ succeeded: 1, failed: 1, failures: [ "private details" ] }),
      response({ error: "private details" }), response({ succeeded: 1, failed: 0 }),
      response({}, Net::HTTPUnauthorized), response("private details") ].each do |reply|
      @adapter.response = reply
      error = assert_raises(Smtp2goDelivery::DeliveryError) { @adapter.deliver!(@message) }
      assert_not_includes error.message, "private details"
    end
  end

  test "does not silently discard blind recipients" do
    @message.bcc = "hidden@example.org"
    assert_raises(Smtp2goDelivery::DeliveryError) { @adapter.deliver!(@message) }
    assert_nil @adapter.request
  end

  private
    def response(data, klass = Net::HTTPOK)
      result = klass.new("1.1", klass == Net::HTTPOK ? "200" : "401", "test")
      result.instance_variable_set(:@read, true)
      result.body = data.is_a?(String) ? data : JSON.generate(data: data)
      result
    end
end
