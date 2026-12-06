# frozen_string_literal: true

# Enlace de rastreo de una guía según la paquetería (texto libre del envío).
# direct: true cuando la URL ya abre esa guía; Correos de México no lo
# permite, así que sólo lleva a su página y el cliente copia el número.
module TrackingLink
  Result = Data.define(:url, :direct)

  CORREOS_URL = 'https://www.correosdemexico.gob.mx/SSLServicios/SeguimientoEnvio/Seguimiento.aspx'

  def self.for(carrier, number)
    name = I18n.transliterate(carrier.to_s).downcase
    code = CGI.escape(number.to_s)

    if name.include?('fedex')
      Result.new(url: "https://www.fedex.com/fedextrack/?trknbr=#{code}", direct: true)
    elsif name.include?('dhl')
      Result.new(url: "https://www.dhl.com/mx-es/home/rastreo.html?tracking-id=#{code}", direct: true)
    elsif name.match?(/correos|sepomex|mexpost/)
      Result.new(url: CORREOS_URL, direct: false)
    else
      Result.new(url: nil, direct: false)
    end
  end
end
