# frozen_string_literal: true

class AddSetAsideAtToSaleOrders < ActiveRecord::Migration[8.0]
  def change
    add_column :sale_orders, :set_aside_at, :datetime
  end
end
