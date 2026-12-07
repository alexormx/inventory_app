# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Correo de número de guía', type: :model do
  let(:order) { create(:sale_order, idempotency_key: SecureRandom.hex(8)) }
  let(:shipment) { order.create_shipment!(carrier: 'FedEx', estimated_delivery: Date.current + 5, status: :pending) }

  def tracking_mail
    have_enqueued_mail(OrderConfirmationMailer, :shipment_tracking)
  end

  it 'avisa al cliente cuando se captura la guía' do
    shipment
    expect { shipment.update!(tracking_number: '123456789012') }
      .to have_enqueued_mail(OrderConfirmationMailer, :shipment_tracking).with(order, corrected: false).once
  end

  it 'reenvía con la guía corregida' do
    shipment.update!(tracking_number: '111')
    expect { shipment.update!(tracking_number: '222') }
      .to have_enqueued_mail(OrderConfirmationMailer, :shipment_tracking).with(order, corrected: true).once
  end

  it 'avisa si el envío se crea ya con guía' do
    expect { order.create_shipment!(carrier: 'DHL', estimated_delivery: Date.current + 5, tracking_number: '999') }
      .to have_enqueued_mail(OrderConfirmationMailer, :shipment_tracking).with(order, corrected: false).once
  end

  it 'avisa aunque en la misma edición se marque entregado' do
    order.payments.create!(amount: order.total_order_value, payment_method: :efectivo, status: 'Completed')
    shipment
    # Cargado desde la orden, como en Admin::ShipmentsController: la orden
    # vuelve a guardar este mismo objeto al pasar a Delivered.
    loaded = order.reload.shipment
    expect { loaded.update!(tracking_number: '555', status: :delivered) }
      .to have_enqueued_mail(OrderConfirmationMailer, :shipment_tracking).with(order, corrected: false).once
  end

  it 'no reenvía si sólo cambian espacios' do
    shipment.update!(tracking_number: '111')
    expect { shipment.update!(tracking_number: ' 111 ') }.not_to tracking_mail
  end

  it 'no avisa si se borra la guía' do
    shipment.update!(tracking_number: '111')
    expect { shipment.update!(tracking_number: nil) }.not_to tracking_mail
  end

  it 'no avisa si cambia otro dato del envío' do
    shipment.update!(tracking_number: '111')
    expect { shipment.update!(estimated_delivery: Date.current + 9) }.not_to tracking_mail
  end

  it 'no avisa en pedidos capturados en el admin o importados' do
    admin_order = create(:sale_order, idempotency_key: nil)
    admin_shipment = admin_order.create_shipment!(carrier: 'FedEx', estimated_delivery: Date.current + 5)
    expect { admin_shipment.update!(tracking_number: 'A00000000MX') }.not_to tracking_mail
  end

  it 'no avisa en entregas personales' do
    shipment.update!(delivery_type: :personal)
    expect { shipment.update!(tracking_number: '111') }.not_to tracking_mail
  end
end
