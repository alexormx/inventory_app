# frozen_string_literal: true

# Registro automático de correos en EmailLog. ApplicationMailer etiqueta el
# mensaje con estas cabeceras; el interceptor las lee y las quita antes de
# entregar.
module EmailLogging
  SOURCE_HEADER = 'X-Email-Log-Source'
  SALE_ORDER_HEADER = 'X-Email-Log-Sale-Order'
end
