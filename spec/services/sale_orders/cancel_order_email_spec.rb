# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Correo de cancelación', type: :model do
  def cancel_mail
    have_enqueued_mail(OrderConfirmationMailer, :order_canceled)
  end

  it 'avisa al cliente cuando se cancela un pedido de la tienda en línea' do
    order = create(:sale_order, status: 'Pending', idempotency_key: SecureRandom.hex(8))
    expect { SaleOrders::CancelOrderService.new(order).call }
      .to have_enqueued_mail(OrderConfirmationMailer, :order_canceled).with(order).once
  end

  it 'no avisa en pedidos capturados en el admin o importados' do
    order = create(:sale_order, status: 'Pending', idempotency_key: nil)
    expect { SaleOrders::CancelOrderService.new(order).call }.not_to cancel_mail
  end

  it 'no reenvía si el pedido ya estaba cancelado' do
    order = create(:sale_order, status: 'Pending', idempotency_key: SecureRandom.hex(8))
    SaleOrders::CancelOrderService.new(order).call
    expect { SaleOrders::CancelOrderService.new(order).call }.not_to cancel_mail
  end

  it 'no avisa si la cancelación se bloquea' do
    order = create(:sale_order, status: 'Pending', idempotency_key: SecureRandom.hex(8))
    order.payments.create!(amount: order.total_order_value, payment_method: :efectivo, status: 'Completed')
    expect do
      SaleOrders::CancelOrderService.new(order.reload).call
    rescue SaleOrders::CancelOrderService::CancellationBlocked
      nil
    end.not_to cancel_mail
  end
end
