# frozen_string_literal: true

require 'rails_helper'

RSpec.describe SaleOrders::SwapPieceForLocated do
  let(:product) { create(:product, skip_seed_inventory: true) }
  let(:sale_order) { create(:sale_order, status: 'Pending') }
  let(:item) { create(:sale_order_item, sale_order: sale_order, product: product, quantity: 1) }
  let(:location) { create(:inventory_location, name: 'Anaquel 7') }
  let!(:piece) do
    create(:inventory, product: product, sale_order: sale_order, sale_order_item: item, status: :reserved,
                       sold_price: 99, inventory_location: nil)
  end
  let!(:replacement) { create(:inventory, product: product, status: :available, inventory_location: location) }

  def swap(inventory_id: piece.id, replacement_id: replacement.id)
    described_class.call(sale_order: sale_order, inventory_id: inventory_id, replacement_id: replacement_id)
  end

  it 'pasa el apartado a la pieza con ubicación y libera la pieza sin ubicación' do
    swap

    replacement.reload
    expect(replacement).to be_reserved
    expect(replacement.sale_order_id).to eq(sale_order.id)
    expect(replacement.sale_order_item_id).to eq(item.id)
    expect(replacement.sold_price).to eq(99)
    expect(replacement.inventory_location_id).to eq(location.id)

    piece.reload
    expect(piece).to be_available
    expect(piece.sale_order_id).to be_nil
    expect(piece.sale_order_item_id).to be_nil
  end

  it 'conserva la ubicación cuando la pieza ya estaba vendida' do
    piece.update_columns(status: Inventory.statuses[:sold])
    swap
    replacement.reload
    expect(replacement).to be_sold
    expect(replacement.inventory_location_id).to eq(location.id)
  end

  it 'lista como candidatas solo piezas libres, con ubicación y de la misma condición' do
    create(:inventory, product: product, status: :available, inventory_location: nil)
    create(:inventory, product: product, status: :available, inventory_location: location, item_condition: :misb)
    create(:inventory, status: :available, inventory_location: location)

    expect(described_class.candidates_for(piece)).to contain_exactly(replacement)
  end

  it 'no ofrece candidatas a una pieza que ya tiene ubicación' do
    piece.update_columns(inventory_location_id: location.id)
    expect(described_class.candidates_for(piece)).to be_empty
  end

  it 'rechaza una pieza de reemplazo que no es candidata' do
    other = create(:inventory, status: :available, inventory_location: location)
    expect { swap(replacement_id: other.id) }.to raise_error(described_class::Error)
    expect(piece.reload.sale_order_id).to eq(sale_order.id)
  end

  it 'rechaza una pieza que no es del pedido' do
    foreign = create(:inventory, product: product, status: :reserved, sale_order: create(:sale_order))
    expect { swap(inventory_id: foreign.id) }.to raise_error(described_class::Error)
  end
end
