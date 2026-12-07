# frozen_string_literal: true

require 'rails_helper'

RSpec.describe OrderConfirmationMailer, type: :mailer do
  describe '#order_canceled' do
    let(:order) { create(:sale_order, status: 'Pending') }
    let(:mail) { described_class.order_canceled(order) }

    it 'va al cliente con el número de pedido en el asunto' do
      expect(mail.to).to eq([order.user.email])
      expect(mail.subject).to eq("Tu pedido ##{order.id} fue cancelado - Pasatiempos")
    end

    it 'avisa la cancelación y da un contacto para dudas' do
      [mail.html_part.decoded, mail.text_part.decoded].each do |body|
        expect(body).to include("##{order.id}")
        expect(body).to include('fue cancelado')
        expect(body).to include('soporte@pasatiempos.com.mx')
      end
    end

    it 'queda ligado al pedido en la bitácora' do
      expect { mail.deliver_now }.to change(EmailLog, :count).by(1)
      expect(EmailLog.last).to have_attributes(sale_order_id: order.id, mailer_action: 'order_canceled')
    end
  end
end
