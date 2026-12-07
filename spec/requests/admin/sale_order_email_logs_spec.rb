# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Correos en la ficha del pedido', type: :request do
  before { sign_in create(:user, :admin) }

  def log_for(order, subject)
    EmailLog.create!(to: 'ana@example.com', subject: subject, mailer: 'OrderConfirmationMailer',
                     mailer_action: 'payment_confirmation', sale_order: order, status: 'sent')
  end

  it 'muestra solo los correos del pedido' do
    order = create(:sale_order)
    log_for(order, 'Recibimos tu pago A')
    log_for(create(:sale_order), 'Recibimos tu pago B')

    get admin_sale_order_path(order)
    expect(response.body).to include('Correos', 'Recibimos tu pago A')
    expect(response.body).not_to include('Recibimos tu pago B')
  end

  it 'dice cuando no hay correos' do
    get admin_sale_order_path(create(:sale_order))
    expect(response.body).to include('No se han enviado correos de este pedido')
  end
end
