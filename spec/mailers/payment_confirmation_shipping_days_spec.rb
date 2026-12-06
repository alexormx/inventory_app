# frozen_string_literal: true

require 'rails_helper'

RSpec.describe OrderConfirmationMailer, type: :mailer do
  describe '#payment_confirmation con días de envío' do
    let(:order) do
      create(:sale_order).tap do |o|
        create(:order_shipping_address, sale_order: o, shipping_method: 'correos',
                                        raw_address_json: { 'shipping_method_name' => 'Correos de México' })
      end
    end
    let(:mail) { described_class.payment_confirmation(order.reload) }

    it 'avisa que Correos de México sale los sábados' do
      [mail.html_part.decoded, mail.text_part.decoded].each do |body|
        expect(body).to include('salen los sábados')
        expect(body).not_to include('jueves')
      end
    end

    it 'ya no promete un aviso de envío' do
      [mail.html_part.decoded, mail.text_part.decoded].each do |body|
        expect(body).not_to include('Te notificaremos cuando tu pedido sea enviado')
      end
    end
  end
end
