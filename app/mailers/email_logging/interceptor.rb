# frozen_string_literal: true

module EmailLogging
  # Antes de entregar: crea el EmailLog en "sending" y retira las cabeceras
  # internas. Nunca impide el envío: cualquier error sólo se registra.
  class Interceptor
    def self.delivering_email(message)
      source = take_header(message, SOURCE_HEADER)
      sale_order_id = take_header(message, SALE_ORDER_HEADER)

      mailer, action = source.to_s.split('#', 2)
      message.add_message_id if message.message_id.blank?

      attrs = {
        to: join(message.to), cc: join(message.cc), bcc: join(message.bcc), from: join(message.from),
        subject: message.subject, mailer: mailer, mailer_action: action,
        sale_order_id: sale_order_id.presence, message_id: message.message_id, status: 'sending'
      }
      attrs.merge!(bodies(message)) unless mailer.to_s.start_with?('Devise::')

      EmailLog.create!(attrs)
    rescue StandardError => e
      Rails.logger.error("[EmailLog] No se pudo registrar el correo (#{e.class})")
    end

    def self.take_header(message, name)
      field = message[name]
      return nil if field.nil?

      value = field.value
      message[name] = nil
      value
    end

    def self.join(list)
      Array(list).join(', ').presence
    end

    def self.bodies(message)
      { html_body: part_body(message, 'text/html'), text_body: part_body(message, 'text/plain') }
    end

    def self.part_body(message, mime)
      if message.multipart?
        part = mime == 'text/html' ? message.html_part : message.text_part
        part&.decoded
      elsif message.mime_type == mime
        message.decoded
      end
    end

    private_class_method :take_header, :join, :bodies, :part_body
  end
end
