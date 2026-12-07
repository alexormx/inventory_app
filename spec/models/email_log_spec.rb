# frozen_string_literal: true

require 'rails_helper'

RSpec.describe EmailLog, type: :model do
  def log(**attrs)
    described_class.create!({ to: 'ana@example.com', subject: 'Hola', mailer: 'OrderConfirmationMailer',
                              mailer_action: 'payment_confirmation', status: 'sending' }.merge(attrs))
  end

  describe '#display_status' do
    it 'es :sent cuando el SMTP lo aceptó' do
      expect(log(status: 'sent').display_status).to eq(:sent)
    end

    it 'es :sending mientras es reciente' do
      expect(log(created_at: 2.minutes.ago).display_status).to eq(:sending)
    end

    it 'es :failed cuando lleva más de 10 minutos en sending' do
      expect(log(created_at: 11.minutes.ago).display_status).to eq(:failed)
    end
  end

  it 'filtra por estado visible' do
    stale = log(created_at: 11.minutes.ago)
    fresh = log(created_at: 1.minute.ago)
    sent = log(status: 'sent')

    expect(described_class.with_display_status('failed')).to contain_exactly(stale)
    expect(described_class.with_display_status('sending')).to contain_exactly(fresh)
    expect(described_class.with_display_status('sent')).to contain_exactly(sent)
  end

  it 'busca por correo o número de pedido' do
    order = create(:sale_order)
    mine = log(sale_order: order)
    other = log(to: 'luis@example.com')

    expect(described_class.search('ANA@')).to contain_exactly(mine)
    expect(described_class.search(order.id)).to contain_exactly(mine)
    expect(described_class.search('luis')).to contain_exactly(other)
  end

  it 'encuentra el pedido escrito como se muestra, con #' do
    order = create(:sale_order)
    mine = log(sale_order: order)

    expect(described_class.search("##{order.id}")).to contain_exactly(mine)
  end

  it 'usa una etiqueta legible o el nombre técnico' do
    expect(log.label).to eq('Recibimos tu pago')
    expect(log(mailer: 'FooMailer', mailer_action: 'bar').label).to eq('FooMailer#bar')
  end
end
