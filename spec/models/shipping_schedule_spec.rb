# frozen_string_literal: true

require 'rails_helper'

RSpec.describe ShippingSchedule do
  def order_with(code, name)
    order = create(:sale_order)
    raw = name ? { 'shipping_method_name' => name } : {}
    create(:order_shipping_address, sale_order: order, shipping_method: code, raw_address_json: raw)
    order.reload
  end

  let(:both) { [described_class::SEPOMEX_NOTICE, described_class::FEDEX_DHL_NOTICE] }

  it 'usa los textos acordados' do
    expect(described_class::SEPOMEX_NOTICE).to eq('Los envíos por Correos de México salen los sábados.')
    expect(described_class::FEDEX_DHL_NOTICE).to eq('Los envíos por FedEx y DHL salen los jueves.')
    expect(described_class::PICKUP_NOTICE).to eq('Te contactaremos para coordinar cuándo puedes pasar por él.')
  end

  it 'Correos de México en mayúsculas y con acento sale en sábado' do
    expect(described_class.notices_for(order_with('correos', 'CORREOS DE MÉXICO'))).to eq([described_class::SEPOMEX_NOTICE])
  end

  it 'Sepomex sin nombre guardado cae al código' do
    expect(described_class.notices_for(order_with('sepomex', nil))).to eq([described_class::SEPOMEX_NOTICE])
  end

  it 'FedEx sale en jueves' do
    expect(described_class.notices_for(order_with('fedex', 'Fedex Express'))).to eq([described_class::FEDEX_DHL_NOTICE])
  end

  it 'DHL sale en jueves' do
    expect(described_class.notices_for(order_with('dhl', 'DHL'))).to eq([described_class::FEDEX_DHL_NOTICE])
  end

  it 'recoger en tienda no habla de días de envío' do
    expect(described_class.notices_for(order_with('recoger_tienda', 'Recoger en tienda'))).to eq([described_class::PICKUP_NOTICE])
  end

  it 'otra paquetería muestra ambas líneas' do
    expect(described_class.notices_for(order_with('estafeta', 'Estafeta'))).to eq(both)
  end

  it 'pedido sin dirección de envío muestra ambas líneas' do
    expect(described_class.notices_for(create(:sale_order))).to eq(both)
  end
end
