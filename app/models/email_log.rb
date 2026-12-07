# frozen_string_literal: true

# Un correo que la app intentó enviar. Lo escriben
# EmailLogging::Interceptor (antes de entregar, en "sending") y
# EmailLogging::Observer (cuando el SMTP lo acepta, "sent"). Si la entrega
# falla, se queda en "sending" y pasado STALE_AFTER se muestra como
# "No enviado".
class EmailLog < ApplicationRecord
  STALE_AFTER = 10.minutes

  LABELS = {
    'OrderConfirmationMailer#order_confirmation' => 'Confirmación de pedido',
    'OrderConfirmationMailer#mercado_pago_ticket' => 'Ficha de pago',
    'OrderConfirmationMailer#payment_confirmation' => 'Recibimos tu pago',
    'OrderConfirmationMailer#shipment_tracking' => 'Guía de envío',
    'OrderConfirmationMailer#order_canceled' => 'Pedido cancelado',
    'PreorderMailer#assigned' => 'Preventa lista',
    'WhatsappRequestMailer#new_request_admin' => 'Aviso de pedido WhatsApp',
    'Devise::Mailer#confirmation_instructions' => 'Confirmar cuenta',
    'Devise::Mailer#reset_password_instructions' => 'Restablecer contraseña',
    'Devise::Mailer#email_changed' => 'Correo cambiado',
    'Devise::Mailer#password_change' => 'Contraseña cambiada'
  }.freeze

  belongs_to :sale_order, optional: true

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  def self.search(query)
    # La tabla muestra los pedidos como "#SO-...": se acepta igual al buscar.
    q = query.to_s.strip.delete_prefix('#').strip
    return all if q.blank?

    where('email_logs."to" ILIKE :p OR email_logs.sale_order_id = :q',
          p: "%#{sanitize_sql_like(q)}%", q: q)
  end

  def self.with_display_status(status)
    cutoff = STALE_AFTER.ago
    case status.to_s
    when 'sent' then where(status: 'sent')
    when 'failed' then where(status: 'failed').or(where(status: 'sending', created_at: ...cutoff))
    when 'sending' then where(status: 'sending', created_at: cutoff..)
    else all
    end
  end

  def label
    key = "#{mailer}##{mailer_action}"
    LABELS.fetch(key, key)
  end

  def display_status
    return :sent if status == 'sent'
    return :failed if status == 'failed' || created_at < STALE_AFTER.ago

    :sending
  end

  # Los correos de Devise llevan enlaces que dan acceso a la cuenta.
  def body_stored?
    !mailer.to_s.start_with?('Devise::')
  end
end
