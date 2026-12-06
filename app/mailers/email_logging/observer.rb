# frozen_string_literal: true

module EmailLogging
  # Después de que el SMTP acepta el mensaje: marca su EmailLog como enviado.
  class Observer
    def self.delivered_email(message)
      return if message.message_id.blank?

      now = Time.current
      EmailLog.where(message_id: message.message_id, status: 'sending')
              .update_all(status: 'sent', sent_at: now, updated_at: now)
    rescue StandardError => e
      Rails.logger.error("[EmailLog] No se pudo marcar el correo como enviado (#{e.class})")
    end
  end
end
