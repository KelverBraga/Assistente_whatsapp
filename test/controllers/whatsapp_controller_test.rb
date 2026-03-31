# frozen_string_literal: true

require "test_helper"
require "openssl"
require "base64"

class WhatsappControllerTest < ActionDispatch::IntegrationTest
  setup do
    @twilio_auth_token = "twilio_auth_token_test"
    ENV["TWILIO_AUTH_TOKEN"] = @twilio_auth_token
  end

  teardown do
    ENV.delete("TWILIO_AUTH_TOKEN")
  end

  test "webhook rejects when auth token not configured" do
    ENV.delete("TWILIO_AUTH_TOKEN")
    post whatsapp_webhook_url, params: { "Body" => "oi" }
    assert_response :forbidden
  end

  test "webhook rejects when signature missing" do
    post whatsapp_webhook_url, params: { "Body" => "oi" }
    assert_response :forbidden
  end

  test "webhook rejects when signature invalid" do
    post whatsapp_webhook_url, params: { "Body" => "oi" },
         headers: { "X-Twilio-Signature" => "invalid" }
    assert_response :forbidden
  end

  test "webhook accepts with valid signature and returns twiml" do
    params_hash = { "Body" => "Olá" }
    signature = twilio_signature_for(whatsapp_webhook_url, params_hash, @twilio_auth_token)

    post whatsapp_webhook_url, params: params_hash,
         headers: { "X-Twilio-Signature" => signature }

    assert_response :ok
    assert_equal "application/xml", response.media_type
    assert_includes response.body, "<Response>"
    assert_includes response.body, "<Message>"
    assert_includes response.body, "Recebi:"
  end

  private

  def twilio_signature_for(url, params_hash, token)
    data = +"#{url}"
    params_hash.to_h.sort_by { |k, _v| k.to_s }.each do |k, v|
      data << k.to_s
      data << v.to_s
    end

    digest = OpenSSL::HMAC.digest(OpenSSL::Digest.new("sha1"), token, data)
    Base64.strict_encode64(digest)
  end
end
