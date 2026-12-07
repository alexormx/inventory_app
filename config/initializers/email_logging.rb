# frozen_string_literal: true

# Bitácora de correos enviados (Admin › Correos enviados).
# No usar config.action_mailer.interceptors/observers: en producción algo
# carga ActionMailer::Base durante el arranque, antes de que el autoloader
# conozca app/mailers, y el boot truena con NameError (deploy v852 rechazado).
Rails.application.config.after_initialize do
  ActionMailer::Base.register_interceptor(EmailLogging::Interceptor)
  ActionMailer::Base.register_observer(EmailLogging::Observer)
end
