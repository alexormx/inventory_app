# frozen_string_literal: true

# Qué día sale cada paquetería, para avisarle al cliente en "Recibimos tu
# pago". Se decide por el envío que eligió en el checkout (snapshot en
# order_shipping_addresses); si no se reconoce, se muestran ambos días.
module ShippingSchedule
  SEPOMEX_NOTICE = 'Los envíos por Correos de México salen los sábados.'
  FEDEX_DHL_NOTICE = 'Los envíos por FedEx y DHL salen los jueves.'
  PICKUP_NOTICE = 'Te contactaremos para coordinar cuándo puedes pasar por él.'

  SEPOMEX_PATTERN = /correos|sepomex|mexpost/
  FEDEX_DHL_PATTERN = /fedex|dhl/

  def self.notices_for(sale_order)
    snapshot = sale_order.order_shipping_address
    return [SEPOMEX_NOTICE, FEDEX_DHL_NOTICE] if snapshot.nil?
    return [PICKUP_NOTICE] if SaleOrder::PICKUP_SHIPPING_CODES.include?(snapshot.shipping_method)

    text = I18n.transliterate("#{snapshot.shipping_method} #{snapshot.shipping_method_name}").downcase
    return [SEPOMEX_NOTICE] if text.match?(SEPOMEX_PATTERN)
    return [FEDEX_DHL_NOTICE] if text.match?(FEDEX_DHL_PATTERN)

    [SEPOMEX_NOTICE, FEDEX_DHL_NOTICE]
  end
end
