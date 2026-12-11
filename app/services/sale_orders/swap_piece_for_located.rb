# frozen_string_literal: true

module SaleOrders
  # Cambia una pieza apartada que no tiene ubicación por otra libre del mismo
  # producto y condición que sí está ubicada, para poder encontrarla al
  # preparar el paquete. El costo de la venta vive en la línea del pedido
  # (unit_acquisition_cost), así que el cambio no altera la utilidad.
  class SwapPieceForLocated
    class Error < StandardError; end

    SWAPPABLE_STATUSES = %w[reserved sold].freeze
    CANDIDATE_LIMIT = 10

    def self.candidates_for(piece)
      return Inventory.none unless swappable?(piece)

      Inventory.where(product_id: piece.product_id, item_condition: piece.item_condition,
                      status: :available, sale_order_id: nil)
               .where.not(inventory_location_id: nil)
               .includes(:inventory_location)
               .order(:inventory_location_id, :id)
               .limit(CANDIDATE_LIMIT)
    end

    def self.swappable?(piece)
      SWAPPABLE_STATUSES.include?(piece.status) && piece.inventory_location_id.nil?
    end

    def self.call(...)
      new(...).call
    end

    def initialize(sale_order:, inventory_id:, replacement_id:)
      @sale_order = sale_order
      @inventory_id = inventory_id
      @replacement_id = replacement_id
    end

    def call
      Inventory.transaction do
        piece = @sale_order.inventories.lock.find_by(id: @inventory_id)
        raise Error, 'La pieza no pertenece a este pedido.' unless piece
        raise Error, 'Solo se puede cambiar una pieza apartada sin ubicación.' unless self.class.swappable?(piece)

        replacement = self.class.candidates_for(piece).lock.find_by(id: @replacement_id)
        raise Error, 'La pieza de reemplazo ya no está disponible con ubicación.' unless replacement

        now = Time.current
        # update_all: el callback de estado borraría la ubicación de una pieza
        # vendida, y la ubicación es justo lo que buscamos conservar.
        Inventory.where(id: replacement.id).update_all(
          status: Inventory.statuses[piece.status], sale_order_id: piece.sale_order_id,
          sale_order_item_id: piece.sale_order_item_id, sold_price: piece.sold_price,
          status_changed_at: now, updated_at: now
        )
        piece.update!(status: :available, sale_order_id: nil, sale_order_item_id: nil, sold_price: nil,
                      status_changed_at: now)
        replacement.reload
      end
    end
  end
end
