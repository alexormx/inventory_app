# frozen_string_literal: true

class OrderConfirmationMailer < ApplicationMailer
  def order_confirmation(sale_order)
    @sale_order = sale_order
    @user = sale_order.user
    @items = sale_order.sale_order_items.includes(:product)
    @shipping_address = sale_order.order_shipping_address
    @payment = sale_order.payments.order(:created_at, :id).last
    # Datos vigentes del método (CLABE, banco, instrucciones) para que el
    # correo diga cómo pagar; antes solo remitía a "lo que viste en el checkout".
    @payment_method_record = PaymentMethod.find_by(code: @payment&.payment_method)

    mail(
      to: @user.email,
      subject: "Confirmación de Pedido ##{@sale_order.id} - Pasatiempos"
    )
  end

  # Ficha de OXXO/SPEI de Mercado Pago, en cuanto Mercado Pago la genera.
  def mercado_pago_ticket(sale_order)
    @sale_order = sale_order
    @user = sale_order.user
    @payment = sale_order.payments.mercado_pago.where.not(provider_ticket_url: nil).order(:created_at).last
    return if @payment.nil?

    mail(
      to: @user.email,
      subject: "Ficha de pago de tu pedido ##{@sale_order.id} - Pasatiempos"
    )
  end

  # Número de guía para que el cliente rastree su paquete; con corrected: true
  # cuando se corrigió una guía capturada mal.
  def shipment_tracking(sale_order, corrected: false)
    @sale_order = sale_order
    @user = sale_order.user
    @shipment = sale_order.shipment
    @corrected = corrected
    @tracking_number = @shipment.tracking_number.to_s.strip
    @tracking = TrackingLink.for(@shipment.carrier, @tracking_number)

    subject = if corrected
                "Actualizamos la guía de tu pedido ##{@sale_order.id} - Pasatiempos"
              else
                "Tu pedido ##{@sale_order.id} va en camino - Pasatiempos"
              end
    mail(to: @user.email, subject: subject)
  end

  # Aviso simple de que el pedido se canceló, con contacto para dudas. Sólo
  # se cancelan pedidos pendientes y sin pago, así que no hay reembolso.
  def order_canceled(sale_order)
    @sale_order = sale_order
    @user = sale_order.user

    mail(to: @user.email, subject: "Tu pedido ##{@sale_order.id} fue cancelado - Pasatiempos")
  end

  def payment_confirmation(sale_order)
    @sale_order = sale_order
    @user = sale_order.user

    mail(
      to: @user.email,
      subject: "Recibimos tu pago - Pedido ##{@sale_order.id} - Pasatiempos"
    )
  end
end
