# frozen_string_literal: true

module SaleOrders
  # Revisa, ANTES de guardar un pedido capturado en el admin, qué líneas no se
  # cubren con piezas ubicadas de su misma condición. Dos casos piden que el
  # admin lo vea y confirme a mano:
  #
  #   * unlocated: hay piezas de esa condición recibidas pero sin ubicación.
  #     Al guardar entran a la cola de preventas y el asignador las toma, así
  #     que la orden queda con una pieza que nadie sabe dónde buscar.
  #   * other_conditions: no alcanza con esa condición, pero hay piezas libres
  #     de OTRA condición. Nunca se asignan solas (una MIB no cubre una línea
  #     Nuevo), así que normalmente significa que la condición de la línea
  #     está mal capturada.
  #
  # Sólo lee; trabaja sobre el pedido en memoria (cantidades y condiciones
  # aún sin guardar) y las piezas ya asignadas en la base.
  class InventoryWarnings
    Warning = Struct.new(:line, :product_name, :condition, :shortfall, :unlocated, :other_conditions,
                         keyword_init: true) do
      def unlocated? = unlocated.positive?
      def other_conditions? = other_conditions.any?
    end

    # También en Preparación: ahí todavía se agregan líneas y es donde más
    # duele descubrir la condición equivocada (ya no entran a la cola).
    ACTIVE_STATUSES = (QueueShortageAsPreorders::ACTIVE_STATUSES + ['Preparing']).freeze

    def self.call(sale_order) = new(sale_order).call

    def initialize(sale_order)
      @sale_order = sale_order
    end

    # @return [Array<Warning>]
    def call
      return [] unless ACTIVE_STATUSES.include?(@sale_order.status)

      @sale_order.sale_order_items.reject(&:marked_for_destruction?).filter_map { |line| warning_for(line) }
    end

    private

    def warning_for(line)
      return if line.product_id.blank? || line.item_condition.blank?

      needed = line.immediate_quantity - assigned_count(line)
      return if needed <= 0

      shortfall = needed - free(Inventory.customer_sellable, line).count
      return if shortfall <= 0

      unlocated = [free(Inventory.committable, line).where(status: :available, inventory_location_id: nil).count,
                   shortfall].min
      others = other_conditions(line)
      return if unlocated.zero? && others.empty?

      Warning.new(line: line, product_name: line.product&.product_name, condition: line.item_condition,
                  shortfall: shortfall, unlocated: unlocated, other_conditions: others)
    end

    def assigned_count(line)
      line.persisted? ? Inventory.where(sale_order_item_id: line.id).count : 0
    end

    def free(supply, line)
      Inventories::Availability.claimable(supply)
                               .where(product_id: line.product_id, item_condition: line.item_condition)
    end

    # { 'mib' => 1, ... } con las piezas libres de las demás condiciones.
    def other_conditions(line)
      Inventories::Availability.claimable(Inventory.committable)
                               .where(product_id: line.product_id)
                               .where.not(item_condition: line.item_condition)
                               .group(:item_condition)
                               .count
                               .transform_keys { |key| Inventories::Availability.normalize_condition(key) }
    end
  end
end
