# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin::Products search: condición sugerida', type: :request do
  let(:location) { create(:inventory_location) }

  before { sign_in create(:user, :admin) }

  def result_for(product)
    get search_admin_products_path(query: product.product_sku)
    response.parsed_body.find { |p| p['id'] == product.id }
  end

  it 'sugiere la condición que tiene piezas cuando no hay nuevas (coleccionable suelto)' do
    product = create(:product, skip_seed_inventory: true, product_sku: 'COLAUT-LOOSE-1')
    create(:inventory, product: product, status: :available, item_condition: 'loose', inventory_location: location)

    json = result_for(product)

    expect(json['default_condition']).to eq('loose')
    expect(json['stock_by_condition']).to eq('loose' => 1)
  end

  it 'prefiere Nuevo cuando hay piezas nuevas' do
    product = create(:product, skip_seed_inventory: true, product_sku: 'MIX-COND-1')
    create(:inventory, product: product, status: :available, item_condition: 'brand_new', inventory_location: location)
    create_list(:inventory, 2, product: product, status: :available, item_condition: 'loose', inventory_location: location)

    expect(result_for(product)['default_condition']).to eq('brand_new')
  end

  it 'sin piezas libres sugiere Nuevo' do
    product = create(:product, skip_seed_inventory: true, product_sku: 'EMPTY-COND-1')

    json = result_for(product)
    expect(json['default_condition']).to eq('brand_new')
    expect(json['stock_by_condition']).to eq({})
  end
end
