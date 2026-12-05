# frozen_string_literal: true

require 'rails_helper'

RSpec.describe SaleOrders::InventoryWarnings do
  it 'avisa también en Preparación cuando la línea pide una condición sin piezas' do
    product = create(:product, skip_seed_inventory: true)
    create(:inventory, product: product, status: :available, item_condition: 'loose',
                       inventory_location: create(:inventory_location))
    order = create(:sale_order, status: 'Preparing')
    order.sale_order_items.build(product: product, quantity: 1, item_condition: 'brand_new',
                                 unit_cost: 40, unit_selling_price: 100, unit_final_price: 100)

    warnings = described_class.call(order)

    expect(warnings.size).to eq(1)
    expect(warnings.first.other_conditions).to eq('loose' => 1)
  end
end
