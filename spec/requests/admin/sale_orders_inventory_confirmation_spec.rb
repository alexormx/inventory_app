# frozen_string_literal: true

require 'rails_helper'

# SO-202611-003: la línea quedó "Nuevo" (el formulario no tenía condición), la
# única pieza era MIB sin ubicación, la línea se fue a preventa y el envío se
# registró como "shipped" con la línea vacía. Estas pruebas fijan las tres
# protecciones: condición en la línea, advertencia con confirmación antes de
# guardar, y confirmación al enviar/entregar una orden con piezas faltantes.
RSpec.describe 'Admin sale orders: inventory confirmation', type: :request do
  let(:admin) { create(:user, :admin) }
  let(:customer) { create(:user, credit_enabled: true) }
  let(:product) { create(:product, skip_seed_inventory: true) }
  let(:location) { create(:inventory_location) }

  before { sign_in admin }

  def order_params(condition: 'brand_new', quantity: 1)
    {
      sale_order: {
        user_id: customer.id, order_date: Time.zone.today, status: 'Pending',
        subtotal: 100, tax_rate: 0, total_tax: 0, total_order_value: 100,
        sale_order_items_attributes: {
          '0' => { product_id: product.id, item_condition: condition, quantity: quantity, unit_cost: 40,
                   unit_final_price: 100, total_line_cost: 100 * quantity }
        }
      }
    }
  end

  def unlocated_piece(condition)
    create(:inventory, product: product, status: :available, item_condition: condition, inventory_location: nil)
  end

  def located_piece(condition)
    row = create(:inventory, product: product, status: :damaged, item_condition: condition)
    row.update_columns(status: Inventory.statuses[:available], inventory_location_id: location.id)
    row
  end

  describe 'saving an order' do
    it 'stops and warns when the only stock has no location' do
      unlocated_piece(:brand_new)

      expect { post admin_sale_orders_path, params: order_params }.not_to change(SaleOrder, :count)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include('sin ubicación física')
      expect(response.body).to include('confirm_inventory_warnings')
    end

    it 'warns when the free stock is of another condition' do
      unlocated_piece(:mib)

      post admin_sale_orders_path, params: order_params(condition: 'brand_new')

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include('MIB - Mint In Box')
      expect(response.body).to include('cambia la condición de la línea')
    end

    it 'assigns the unlocated piece once the admin confirms' do
      piece = unlocated_piece(:brand_new)

      post admin_sale_orders_path, params: order_params.merge(confirm_inventory_warnings: '1')

      line = SaleOrder.order(:created_at).last.sale_order_items.sole
      expect(piece.reload.sale_order_item_id).to eq(line.id)
    end

    it 'saves the chosen condition and takes the matching piece' do
      piece = located_piece(:mib)

      post admin_sale_orders_path, params: order_params(condition: 'mib')

      line = SaleOrder.order(:created_at).last.sale_order_items.sole
      aggregate_failures do
        expect(line.item_condition).to eq('mib')
        expect(piece.reload.sale_order_item_id).to eq(line.id)
      end
    end

    it 'saves without warning when located stock covers the line' do
      located_piece(:brand_new)

      expect { post admin_sale_orders_path, params: order_params }.to change(SaleOrder, :count).by(1)
    end

    it 'serves a waiting line when its condition is corrected' do
      piece = unlocated_piece(:mib)
      post admin_sale_orders_path, params: order_params.merge(confirm_inventory_warnings: '1')
      order = SaleOrder.order(:created_at).last
      line = order.sale_order_items.sole
      expect(line.preorder_quantity).to eq(1)

      patch admin_sale_order_path(order), params: {
        confirm_inventory_warnings: '1',
        sale_order: { sale_order_items_attributes: { '0' => { id: line.id, item_condition: 'mib' } } }
      }

      aggregate_failures do
        expect(line.reload.item_condition).to eq('mib')
        expect(piece.reload.sale_order_item_id).to eq(line.id)
        expect(line.preorder_quantity).to eq(0)
      end
    end
  end

  describe 'dispatching an order with missing pieces' do
    let(:sale_order) { create(:sale_order, user: customer, status: 'Preparing', credit_override: true) }

    before { create(:sale_order_item, sale_order: sale_order, product: product, quantity: 1) }

    it 'blocks shipping from the shipment form until confirmed' do
      post admin_sale_order_shipments_path(sale_order),
           params: { shipment: { carrier: 'Sepomex', status: 'shipped', estimated_delivery: Time.zone.today } },
           as: :turbo_stream

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include('Faltan piezas por asignar')
      expect(sale_order.reload.shipment).to be_nil
    end

    it 'ships from the shipment form when the admin confirms' do
      post admin_sale_order_shipments_path(sale_order),
           params: { shipment: { carrier: 'Sepomex', status: 'shipped', estimated_delivery: Time.zone.today,
                                 allow_missing_pieces: '1' } },
           as: :turbo_stream

      expect(sale_order.reload.shipment).to be_shipped
    end

    it 'blocks Despachar Paquete until confirmed' do
      create(:shipment, sale_order: sale_order, status: :pending)

      post ship_admin_sale_order_path(sale_order), params: { carrier: 'Sepomex' }
      expect(sale_order.reload.shipment).to be_pending
      follow_redirect!
      expect(response.body).to include('Faltan piezas por asignar')

      post ship_admin_sale_order_path(sale_order), params: { carrier: 'Sepomex', allow_missing_pieces: '1' }
      expect(sale_order.reload.shipment).to be_shipped
    end

    it 'blocks personal delivery until confirmed' do
      post personal_deliver_admin_sale_order_path(sale_order)
      expect(sale_order.reload.status).to eq('Preparing')

      post personal_deliver_admin_sale_order_path(sale_order), params: { allow_missing_pieces: '1' }
      expect(sale_order.reload.status).to eq('Delivered')
    end

    it 'ships without asking when every piece is assigned' do
      line = sale_order.sale_order_items.sole
      create(:inventory, product: product, status: :reserved, sale_order: sale_order, sale_order_item: line)
      create(:shipment, sale_order: sale_order, status: :pending)

      post ship_admin_sale_order_path(sale_order), params: { carrier: 'Sepomex' }

      expect(sale_order.reload.shipment).to be_shipped
    end
  end

  it 'does not let a line with assigned pieces change condition' do
    order = create(:sale_order, user: customer)
    line = create(:sale_order_item, sale_order: order, product: product)
    create(:inventory, product: product, status: :reserved, sale_order: order, sale_order_item: line)

    expect(line.update(item_condition: 'mib')).to be(false)
    expect(line.errors[:item_condition]).to be_present
  end
end
