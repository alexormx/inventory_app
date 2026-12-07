# frozen_string_literal: true

require 'rails_helper'

RSpec.describe TrackingLink do
  it 'FedEx abre la guía directo' do
    link = described_class.for('FedEx', '123456789012')
    expect(link.url).to eq('https://www.fedex.com/fedextrack/?trknbr=123456789012')
    expect(link.direct).to be(true)
  end

  it 'DHL abre la guía directo' do
    link = described_class.for('dhl express', '1234567890')
    expect(link.url).to eq('https://www.dhl.com/mx-es/home/rastreo.html?tracking-id=1234567890')
    expect(link.direct).to be(true)
  end

  it 'Correos de México lleva a su página de rastreo' do
    link = described_class.for('Correos de México', 'MX123')
    expect(link.url).to eq('https://www.correosdemexico.gob.mx/SSLServicios/SeguimientoEnvio/Seguimiento.aspx')
    expect(link.direct).to be(false)
  end

  it 'SEPOMEX también es Correos de México' do
    expect(described_class.for('SEPOMEX', 'MX1').url).to include('correosdemexico.gob.mx')
  end

  it 'otra paquetería no tiene enlace' do
    expect(described_class.for('Estafeta', 'X').url).to be_nil
  end

  it 'escapa la guía en la URL' do
    expect(described_class.for('FedEx', '12 34&x').url).to eq('https://www.fedex.com/fedextrack/?trknbr=12+34%26x')
  end
end
