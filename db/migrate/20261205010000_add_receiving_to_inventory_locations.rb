# frozen_string_literal: true

# Marca UNA ubicación como "Recepción": espacio temporal donde caen las piezas
# recibidas de una compra y donde se pueden dejar las que están físicamente en
# tienda sin estante asignado. Al tener ubicación, cuentan como stock real y se
# asignan normalmente a órdenes de venta.
class AddReceivingToInventoryLocations < ActiveRecord::Migration[8.0]
  def change
    add_column :inventory_locations, :receiving, :boolean, default: false, null: false
    add_index :inventory_locations, :receiving, unique: true, where: 'receiving',
                                                name: 'index_inventory_locations_one_receiving'
  end
end
