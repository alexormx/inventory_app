# frozen_string_literal: true

require 'rails_helper'

RSpec.describe OrderConfirmationMailer, type: :mailer do
  describe '#shipment_tracking' do
    let(:user) { create(:user, email: 'ana@example.com') }
    let(:order) { create(:sale_order, user: user) }

    def ship(carrier, number)
      order.create_shipment!(carrier: carrier, estimated_delivery: Date.current + 5, tracking_number: number)
      order.reload
    end

    def bodies(mail)
      [mail.html_part.decoded, mail.text_part.decoded]
    end

    it 'manda la guía de FedEx con su enlace de rastreo' do
      mail = described_class.shipment_tracking(ship('FedEx', '123456789012'))
      expect(mail.to).to eq(['ana@example.com'])
      expect(mail.subject).to eq("Tu pedido ##{order.id} va en camino - Pasatiempos")
      bodies(mail).each do |body|
        expect(body).to include('123456789012', 'FedEx', 'https://www.fedex.com/fedextrack/?trknbr=123456789012')
      end
      expect(mail.html_part.decoded).to include('Rastrear mi pedido')
    end

    it 'usa el asunto de corrección' do
      mail = described_class.shipment_tracking(ship('FedEx', '1'), corrected: true)
      expect(mail.subject).to eq("Actualizamos la guía de tu pedido ##{order.id} - Pasatiempos")
    end

    it 'con Correos de México pide copiar la guía' do
      mail = described_class.shipment_tracking(ship('Correos de México', 'MX123'))
      bodies(mail).each do |body|
        expect(body).to include('correosdemexico.gob.mx', 'copia tu número de guía')
      end
    end

    it 'sin enlace conocido no muestra el botón' do
      mail = described_class.shipment_tracking(ship('Estafeta', 'E1'))
      expect(mail.html_part.decoded).to include('E1')
      expect(mail.html_part.decoded).not_to include('Rastrear mi pedido')
    end

    it 'queda en la bitácora ligado al pedido' do
      described_class.shipment_tracking(ship('DHL', '42')).deliver_now
      expect(EmailLog.last).to have_attributes(mailer_action: 'shipment_tracking', sale_order_id: order.id,
                                               status: 'sent')
      expect(EmailLog.last.label).to eq('Guía de envío')
    end
  end
end
