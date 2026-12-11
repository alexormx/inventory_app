# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin: separar paquete sin pagar y cambiar pieza', type: :request do
  let(:admin) { create(:user, :admin) }
  let(:product) { create(:product, skip_seed_inventory: true) }
  let(:sale_order) do
    create(:sale_order, status: 'Pending', subtotal: 100, tax_rate: 0, total_tax: 0, total_order_value: 100)
  end
  let(:item) { create(:sale_order_item, sale_order: sale_order, product: product, quantity: 1) }
  let(:location) { create(:inventory_location, name: 'Anaquel 7') }
  let!(:piece) do
    create(:inventory, product: product, sale_order: sale_order, sale_order_item: item, status: :reserved,
                       sold_price: 100, inventory_location: nil)
  end

  before { sign_in admin }

  describe 'separar un pedido sin pagar' do
    it 'abre el picking sin cambiar el estado ni crear envío, y lo marca como separado' do
      get prepare_admin_sale_order_path(sale_order)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('Separado (sin pagar)')
      expect(response.body).not_to include('Despachar Paquete')
      sale_order.reload
      expect(sale_order.status).to eq('Pending')
      expect(sale_order.shipment).to be_nil
      expect(sale_order.set_aside_at).to be_present
      expect(piece.reload).to be_reserved
    end

    it 'no cambia la fecha de separado al volver a abrirlo' do
      sale_order.update_column(:set_aside_at, 2.days.ago)
      expect { get prepare_admin_sale_order_path(sale_order) }.not_to(change { sale_order.reload.set_aside_at })
    end

    it 'ofrece el botón en el detalle y muestra que ya está separado' do
      get admin_sale_order_path(sale_order)
      expect(response.body).to include('Separar Paquete')

      sale_order.update_column(:set_aside_at, Time.zone.local(2026, 12, 10, 12, 0))
      get admin_sale_order_path(sale_order)
      expect(response.body).to include('Separado el 10/12/2026')
    end

    it 'sigue sin dejar despachar un pedido pendiente' do
      post ship_admin_sale_order_path(sale_order), params: { carrier: 'DHL' }
      expect(response).to redirect_to(admin_sale_order_path(sale_order))
      expect(sale_order.reload.status).to eq('Pending')
    end
  end

  describe 'cambiar pieza sin ubicación' do
    let!(:replacement) { create(:inventory, product: product, status: :available, inventory_location: location) }

    it 'ofrece la pieza con ubicación en el picking y en el detalle del pedido' do
      get prepare_admin_sale_order_path(sale_order)
      expect(response.body).to include('Cambiar por pieza con ubicación', "##{replacement.id}")

      get admin_sale_order_path(sale_order)
      expect(response.body).to include('Cambiar por pieza con ubicación', "##{replacement.id}")
    end

    it 'intercambia la pieza y regresa a la pantalla de origen' do
      post swap_piece_admin_sale_order_path(sale_order),
           params: { inventory_id: piece.id, replacement_id: replacement.id, return_to: 'prepare' }

      expect(response).to redirect_to(prepare_admin_sale_order_path(sale_order))
      expect(flash[:notice]).to include("##{replacement.id}")
      expect(replacement.reload.sale_order_id).to eq(sale_order.id)
      expect(piece.reload.sale_order_id).to be_nil
    end

    it 'avisa si el cambio no es válido' do
      post swap_piece_admin_sale_order_path(sale_order),
           params: { inventory_id: piece.id, replacement_id: create(:inventory).id }

      expect(response).to redirect_to(admin_sale_order_path(sale_order))
      expect(flash[:alert]).to be_present
      expect(piece.reload.sale_order_id).to eq(sale_order.id)
    end
  end
end
