# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Orden de venta: ubicar en Recepción las piezas que están en la mesa', type: :request do
  let(:admin) { create(:user, :admin) }
  let(:product) do
    create(:product, skip_seed_inventory: true, status: 'active', backorder_allowed: false,
                     product_name: 'Mesa Skyline', product_sku: 'MESA-SKU-1')
  end
  let(:order) { create(:sale_order, status: 'Preparing') }
  let!(:line) do
    create(:sale_order_item, sale_order: order, product: product, quantity: 1,
                             unit_cost: 40, unit_selling_price: 100, unit_final_price: 100, total_line_cost: 100)
  end

  before do
    sign_in admin
    # La línea quedó sin pieza: lo que había no tenía ubicación.
    Inventory.where(sale_order_item_id: line.id).update_all(sale_order_id: nil, sale_order_item_id: nil,
                                                            status: Inventory.statuses[:available],
                                                            inventory_location_id: nil)
  end

  def loose_piece(condition: 'brand_new')
    create(:inventory, product: product, status: :available, inventory_location: nil, item_condition: condition)
  end

  it 'muestra el botón cuando hay piezas sin ubicación y Recepción está configurada' do
    create(:inventory_location, name: 'Mesa', receiving: true)
    loose_piece

    get admin_sale_order_path(order)

    expect(response.body).to include('data-testid="place-missing-in-receiving"')
    expect(response.body).to include('ubicar 1 en Mesa')
  end

  it 'sin Recepción configurada, indica cómo configurarla en lugar del botón' do
    loose_piece

    get admin_sale_order_path(order)

    expect(response.body).not_to include('data-testid="place-missing-in-receiving"')
    expect(response.body).to include('Ubicación de recepción')
  end

  it 'ubica la pieza en Recepción, la asigna como vendida y ya no pide confirmar' do
    mesa = create(:inventory_location, name: 'Mesa', receiving: true)
    piece = loose_piece

    post place_missing_in_receiving_admin_sale_order_path(order)

    piece.reload
    expect(piece.inventory_location_id).to eq(mesa.id)
    expect(piece.sale_order_item_id).to eq(line.id)
    expect(piece.status).to eq('sold')
    expect(order.reload.lines_missing_pieces).to be_empty
    expect(flash[:notice]).to include('1 pieza(s) ubicadas en Recepción')
    expect(InventoryEvent.where(inventory: piece, event_type: 'physical_inventory_verification')
                         .last.metadata['assignment_source']).to eq('sale_order_receiving')
  end

  it 'en una orden pendiente de pago la deja apartada, no vendida' do
    order.update_column(:status, 'Pending')
    create(:inventory_location, name: 'Mesa', receiving: true)
    piece = loose_piece

    post place_missing_in_receiving_admin_sale_order_path(order)

    expect(piece.reload.status).to eq('reserved')
    expect(piece.sale_order_item_id).to eq(line.id)
  end

  it 'no toca piezas de otra condición ni piezas apartadas en un carrito' do
    create(:inventory_location, name: 'Mesa', receiving: true)
    other_condition = loose_piece(condition: 'mib')
    held = loose_piece
    cart = create(:shopping_cart)
    CartInventoryHold.create!(shopping_cart: cart, inventory: held, expires_at: 1.hour.from_now)

    post place_missing_in_receiving_admin_sale_order_path(order)

    expect(other_condition.reload.inventory_location_id).to be_nil
    expect(held.reload.inventory_location_id).to be_nil
    expect(order.reload.lines_missing_pieces).to eq([[line, 1]])
    expect(flash[:alert]).to include('Aún faltan 1')
  end

  it 'sin Recepción configurada no mueve nada y lo explica' do
    piece = loose_piece

    post place_missing_in_receiving_admin_sale_order_path(order)

    expect(piece.reload.inventory_location_id).to be_nil
    expect(flash[:alert]).to include('Ubicación de recepción')
  end
end
