# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Carts::ExpireIdleCartsJob do
  def cart_with_line(idle_for:)
    item = create(:shopping_cart_item, shopping_cart: create(:shopping_cart, :owned))
    item.shopping_cart.update_columns(last_activity_at: idle_for.ago)
    item.shopping_cart
  end

  def empty_cart(idle_for:)
    create(:shopping_cart, :owned).tap { |c| c.update_columns(last_activity_at: idle_for.ago) }
  end

  it 'vence los carritos con líneas y cierra los vacíos tras más de 4 h sin cambios' do
    stale = cart_with_line(idle_for: 5.hours)
    fresh = cart_with_line(idle_for: 1.hour)
    empty = empty_cart(idle_for: 5.hours)
    fresh_empty = empty_cart(idle_for: 1.hour)

    expect(described_class.perform_now).to eq(2)
    aggregate_failures do
      expect(stale.reload.status).to eq('expired')
      expect(fresh.reload.status).to eq('active')
      expect(empty.reload.status).to eq('cleared')
      expect(empty.closed_at).to be_present
      expect(fresh_empty.reload.status).to eq('active')
    end
  end

  it 'no avisa "carrito vencido" por un carrito que se cerró vacío' do
    empty = empty_cart(idle_for: 5.hours)
    described_class.perform_now

    expect(ShoppingCart.where(id: empty.id, status: 'expired')).to be_empty
  end
end
