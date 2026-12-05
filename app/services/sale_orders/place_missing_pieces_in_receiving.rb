# frozen_string_literal: true

module SaleOrders
  # "La pieza está en la mesa": para cada línea a la que le faltan piezas,
  # toma piezas libres SIN ubicación del mismo producto y condición, las ubica
  # en la ubicación de Recepción (con su rastro de auditoría) y las asigna a la
  # línea. Así se puede enviar sin pasar por un estante ni marcar
  # "Enviar de todos modos".
  class PlaceMissingPiecesInReceiving
    SOURCE = 'sale_order_receiving'
    # En estos estados la orden ya está pagada: sus piezas cuentan como vendidas
    # (ver SaleOrder#sync_inventory_status_for_payment_change).
    SOLD_STATUSES = ['Confirmed', 'Preparing', 'In Transit', 'Delivered'].freeze

    Result = Struct.new(:placed, :still_missing, keyword_init: true)

    class Error < StandardError; end

    # Piezas físicas que se pueden mover a Recepción para una línea: libres,
    # disponibles, sin ubicación, misma condición y sin apartar en un carrito.
    def self.candidates(line)
      Inventories::Availability.claimable(
        Inventory.where(product_id: line.product_id, item_condition: line.item_condition,
                        status: :available, sale_order_id: nil, inventory_location_id: nil)
      )
    end

    def self.call(sale_order, actor:)
      new(sale_order, actor: actor).call
    end

    def initialize(sale_order, actor:)
      @sale_order = sale_order
      @actor = actor
    end

    def call
      receiving = InventoryLocation.receiving_location
      raise Error, 'Primero marca una ubicación como "Ubicación de recepción".' unless receiving

      placed = 0
      ActiveRecord::Base.transaction do
        order = SaleOrder.lock.find(@sale_order.id)
        raise Error, 'La orden está cancelada.' if order.status == 'Canceled'

        location = Inventories::LocationAssignment.validated_leaf_location!(receiving.id)
        order.lines_missing_pieces.each do |line, missing|
          placed += place_line(order, line, missing, location)
        end
      end

      Result.new(placed: placed, still_missing: @sale_order.reload.lines_missing_pieces.sum { |_, n| n })
    rescue Inventories::LocationAssignment::InvalidLocation => e
      raise Error, e.message
    end

    private

    def place_line(order, line, missing, location)
      # Mismo orden de bloqueo que el resto de la cadena: producto primero.
      Product.lock.find(line.product_id)
      pieces = self.class.candidates(line).order(:created_at, :id).lock.limit(missing).to_a
      return 0 if pieces.empty?

      pieces.each do |piece|
        Inventories::LocationAssignment.assign_located!(
          piece, location, actor: @actor, source: SOURCE, notes: "Desde la orden #{order.id}"
        )
      end

      line.reload
      # Una preventa en espera ya se atendió sola al quedar ubicada la pieza
      # (Preorders::PreorderAllocator); lo inmediato se aparta aquí.
      InventoryServices::ReserveSaleOrderItem.call(line, strict: false) if still_missing?(line)
      mark_sold(order, line) if SOLD_STATUSES.include?(order.status)
      order.remove_pending_note_for(line) unless still_missing?(line)
      pieces.size
    end

    def still_missing?(line)
      Inventory.where(sale_order_item_id: line.id).count < line.quantity.to_i
    end

    def mark_sold(order, line)
      Inventory.where(sale_order_id: order.id, sale_order_item_id: line.id, status: :reserved)
               .update_all(status: Inventory.statuses[:sold], status_changed_at: Time.current,
                           updated_at: Time.current)
    end
  end
end
