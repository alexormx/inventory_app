# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Ubicación de recepción', type: :request do
  let(:admin) { create(:user, :admin) }
  let(:product) do
    create(:product, skip_seed_inventory: true, status: 'active', preorder_available: true,
                     backorder_allowed: false, product_sku: 'RECV-SKU-1')
  end
  let(:warehouse) { create(:inventory_location, :warehouse) }
  let!(:shelf) { create(:inventory_location, :shelf, parent: warehouse, name: 'Shelf A') }

  before { sign_in admin }

  describe InventoryLocation do
    it 'deja una sola ubicación de recepción: marcar otra libera la anterior' do
      first = create(:inventory_location, name: 'Mesa', receiving: true)
      second = create(:inventory_location, name: 'Recepción', receiving: true)

      expect(first.reload).not_to be_receiving
      expect(second.reload).to be_receiving
      expect(described_class.receiving_location).to eq(second)
    end

    it 'exige que la recepción sea final y no acepta sububicaciones' do
      expect(warehouse.reload.update(receiving: true)).to be(false)
      expect(warehouse.errors[:receiving]).to be_present

      receiving = create(:inventory_location, name: 'Recepción', receiving: true)
      child = build(:inventory_location, :shelf, parent: receiving)
      expect(child).not_to be_valid
      expect(child.errors[:parent_id]).to be_present
    end

    it 'no usa una recepción inactiva' do
      create(:inventory_location, name: 'Recepción', receiving: true, active: false)
      expect(described_class.receiving_location).to be_nil
    end
  end

  describe 'recepción de una compra' do
    def receive_purchase(quantity)
      purchase_order = create(:purchase_order, status: 'Pending')
      item = create(:purchase_order_item, purchase_order: purchase_order, product: product, quantity: quantity)
      purchase_order.update!(status: 'In Transit')
      patch confirm_receipt_admin_purchase_order_path(purchase_order)
      expect(purchase_order.reload.status).to eq('Delivered')
      Inventory.where(purchase_order_item: item)
    end

    it 'deja las piezas recibidas en Recepción, vendibles y asignables' do
      receiving = create(:inventory_location, name: 'Recepción', receiving: true)

      received = receive_purchase(2)

      expect(received.pluck(:status).uniq).to eq(['available'])
      expect(received.pluck(:inventory_location_id).uniq).to eq([receiving.id])
      expect(Inventory.customer_sellable.where(product: product).count).to eq(2)
    end

    it 'sin Recepción configurada, llegan sin ubicación como antes' do
      received = receive_purchase(2)

      expect(received.pluck(:inventory_location_id).uniq).to eq([nil])
      expect(Inventory.customer_sellable.where(product: product)).to be_empty
    end

    it 'las piezas ya apartadas para una preventa también llegan a Recepción' do
      receiving = create(:inventory_location, name: 'Recepción', receiving: true)
      order = create(:sale_order)
      line = create(:sale_order_item, sale_order: order, product: product, quantity: 1, preorder_quantity: 1,
                                      unit_cost: 40, unit_selling_price: 100, unit_final_price: 100,
                                      total_line_cost: 100)
      create(:preorder_reservation, product: product, user: order.user, sale_order: order,
                                    sale_order_item: line, quantity: 1, reserved_at: 2.days.ago)

      received = receive_purchase(2)

      reserved = received.where(sale_order_item_id: line.id)
      expect(reserved.count).to eq(1)
      expect(reserved.first.status).to eq('reserved')
      expect(received.pluck(:inventory_location_id).uniq).to eq([receiving.id])
    end
  end

  it 'una pieza sin ubicación pasada a Recepción se asigna a la orden que la esperaba' do
    receiving = create(:inventory_location, name: 'Recepción', receiving: true)
    piece = create(:inventory, product: product, status: :available, inventory_location: nil)
    order = create(:sale_order)
    line = create(:sale_order_item, sale_order: order, product: product, quantity: 1, preorder_quantity: 1,
                                    unit_cost: 40, unit_selling_price: 100, unit_final_price: 100,
                                    total_line_cost: 100)
    reservation = create(:preorder_reservation, product: product, user: order.user, sale_order: order,
                                                sale_order_item: line, quantity: 1, reserved_at: 2.days.ago)

    post admin_location_assignment_batch_location_path, params: { location_id: receiving.id }
    post admin_location_assignment_batch_lines_path,
         params: { product_id: product.id, quantity: 1, q: product.product_sku }
    post admin_location_assignment_batch_assign_all_path, params: { q: product.product_sku }

    piece.reload
    expect(piece.inventory_location_id).to eq(receiving.id)
    expect(piece.sale_order_item_id).to eq(line.id)
    expect(reservation.reload).not_to be_pending
    expect(order.reload.lines_missing_pieces).to be_empty
  end

  it 'el formulario de ubicaciones permite marcar la recepción' do
    location = create(:inventory_location, name: 'Mesa')
    patch admin_inventory_location_path(location), params: { inventory_location: { receiving: '1' } }

    expect(location.reload).to be_receiving
  end
end
