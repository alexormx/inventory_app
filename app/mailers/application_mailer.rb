# frozen_string_literal: true

class ApplicationMailer < ActionMailer::Base
  default from: 'soporte@pasatiempos.com.mx'
  layout 'mailer'

  # Etiquetas que EmailLogging::Interceptor lee (y quita) para registrar el
  # correo en la bitácora. Devise hereda de aquí (config.parent_mailer).
  after_action :tag_for_email_log

  private

  def tag_for_email_log
    headers[EmailLogging::SOURCE_HEADER] = "#{self.class.name}##{action_name}"
    order = instance_variable_get(:@sale_order)
    headers[EmailLogging::SALE_ORDER_HEADER] = order.id.to_s if order.respond_to?(:id) && order.id.present?
  end
end
