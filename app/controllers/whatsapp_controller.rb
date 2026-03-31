# frozen_string_literal: true

# Webhook Twilio WhatsApp: recebe mensagens e responde via TwiML.
#
# Configure:
# - TWILIO_AUTH_TOKEN (obrigatório) para validar o header X-Twilio-Signature
class WhatsappController < ActionController::Base
  require "openssl"
  require "base64"

  skip_forgery_protection only: %i[webhook send_message]

  def webhook
    unless twilio_signature_valid?
      head :forbidden
      return
    end

    incoming = params["Body"].to_s.strip
    reply = incoming.blank? ? "Envie uma mensagem para eu responder." : "Recebi: #{incoming}"

    render xml: twiml_message(reply), content_type: "application/xml"
  end

  def send_message
    to = params[:to].to_s
    body = params[:body].to_s

    msg = TwilioWhatsapp.new.send_message(to: to, body: body)

    Rails.logger.info(
      "[Twilio] message sid=#{msg.sid} status=#{msg.status} from=#{msg.from} to=#{msg.to} " \
      "error_code=#{msg.error_code.inspect} error_message=#{msg.error_message.inspect}"
    )

    redirect_to root_path,
                notice: "Mensagem criada na Twilio para #{msg.to}. SID: #{msg.sid} · status inicial: #{msg.status}"
  rescue TwilioWhatsapp::ConfigurationError => e
    redirect_to root_path, alert: e.message
  rescue Twilio::REST::RestError => e
    redirect_to root_path,
                alert: "Twilio recusou o envio (#{e.code}): #{e.message}"
  rescue StandardError => e
    redirect_to root_path, alert: "Falha ao enviar: #{e.class} - #{e.message}"
  end

  private

  def twilio_auth_token
    ENV.fetch("TWILIO_AUTH_TOKEN", nil).presence ||
      Rails.application.credentials.dig(:twilio, :auth_token).to_s.presence
  end

  def twilio_signature_valid?
    token = twilio_auth_token
    signature = request.get_header("HTTP_X_TWILIO_SIGNATURE").to_s
    return false if token.blank? || signature.blank?

    expected = compute_twilio_signature(request.original_url, request.request_parameters, token)
    ActiveSupport::SecurityUtils.secure_compare(signature, expected)
  end

  # Algoritmo oficial do Twilio: Base64(HMAC-SHA1(auth_token, url + params_ordenados))
  def compute_twilio_signature(url, params_hash, token)
    data = +"#{url}"
    params_hash.to_h.sort_by { |k, _v| k.to_s }.each do |k, v|
      data << k.to_s
      data << v.to_s
    end

    digest = OpenSSL::HMAC.digest(OpenSSL::Digest.new("sha1"), token, data)
    Base64.strict_encode64(digest)
  end

  def twiml_message(text)
    escaped = ERB::Util.h(text)
    <<~XML
      <?xml version="1.0" encoding="UTF-8"?>
      <Response>
        <Message>#{escaped}</Message>
      </Response>
    XML
  end
end
