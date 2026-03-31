# frozen_string_literal: true

require "twilio-ruby"

class TwilioWhatsapp
  class ConfigurationError < StandardError; end

  TWILIO_WHATSAPP_SANDBOX_FROM = "whatsapp:+14155238886"

  # Mesma regra do #initialize: ENV ou credentials (para o painel da Home não mentir).
  def self.config_status
    account_sid = ENV.fetch("TWILIO_ACCOUNT_SID", nil).presence || Rails.application.credentials.dig(:twilio, :account_sid).to_s.presence
    auth_token = ENV.fetch("TWILIO_AUTH_TOKEN", nil).presence || Rails.application.credentials.dig(:twilio, :auth_token).to_s.presence
    from = ENV.fetch("TWILIO_WHATSAPP_FROM", nil).presence || Rails.application.credentials.dig(:twilio, :whatsapp_from).to_s.presence

    {
      account_sid: account_sid.present?,
      auth_token: auth_token.present?,
      whatsapp_from: from.present? ? "OK" : "opcional (usa Sandbox)"
    }
  end

  def initialize(
    account_sid: ENV.fetch("TWILIO_ACCOUNT_SID", nil).presence || Rails.application.credentials.dig(:twilio, :account_sid).to_s.presence,
    auth_token: ENV.fetch("TWILIO_AUTH_TOKEN", nil).presence || Rails.application.credentials.dig(:twilio, :auth_token).to_s.presence,
    from: ENV.fetch("TWILIO_WHATSAPP_FROM", nil).presence || Rails.application.credentials.dig(:twilio, :whatsapp_from).to_s.presence
  )
    missing = []
    missing << "TWILIO_ACCOUNT_SID" if account_sid.blank?
    missing << "TWILIO_AUTH_TOKEN" if auth_token.blank?
    raise ConfigurationError, "#{missing.join(' e ')} não configurado" if missing.any?

    # Em contas Trial, o mais comum é usar o Sandbox do WhatsApp do Twilio.
    # Se o FROM não estiver configurado, caímos no número padrão do Sandbox.
    from ||= TWILIO_WHATSAPP_SANDBOX_FROM
    @from = normalize_whatsapp(from)
    @client = Twilio::REST::Client.new(account_sid, auth_token)
  end

  def send_message(to:, body:)
    raise ArgumentError, "to é obrigatório" if to.blank?
    raise ArgumentError, "body é obrigatório" if body.blank?

    msg = @client.messages.create(
      from: @from,
      to: normalize_whatsapp(to),
      body: body.to_s
    )

    # Em dev, consulta de novo o status (queued → sent/failed/delivered) para ajudar a debugar entrega.
    if Rails.env.development?
      sleep 2.5
      begin
        msg = @client.messages(msg.sid).fetch
        Rails.logger.info(
          "[Twilio] após 2.5s sid=#{msg.sid} status=#{msg.status} " \
          "error_code=#{msg.try(:error_code).inspect} error_message=#{msg.try(:error_message).inspect}"
        )
      rescue StandardError => e
        Rails.logger.warn("[Twilio] não foi possível atualizar status: #{e.class} #{e.message}")
      end
    end

    msg
  end

  private

  def normalize_whatsapp(value)
    v = value.to_s.strip
    return v if v.start_with?("whatsapp:")

    "whatsapp:#{normalize_e164(v)}"
  end

  # Aceita entradas como "+55 41 99527-3006" e converte para "+5541995273006".
  def normalize_e164(value)
    raw = value.to_s.strip
    cleaned = raw.gsub(/[^\d+]/, "")

    # mantém apenas um '+' inicial, e remove qualquer outro '+'
    cleaned = "+#{cleaned.delete('+')}" if cleaned.start_with?("+")
    cleaned = cleaned.delete("+") unless cleaned.start_with?("+")

    cleaned = "+#{cleaned}" unless cleaned.start_with?("+")

    # valida formato mínimo E.164 (+ e 8-15 dígitos)
    digits = cleaned.delete("+")
    unless digits.match?(/\A\d{8,15}\z/)
      raise ArgumentError, "Número inválido (use E.164): #{value.inspect}"
    end

    "+#{digits}"
  end
end

