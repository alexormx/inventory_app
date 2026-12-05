# frozen_string_literal: true

class PurchaseOrder < ApplicationRecord
  include CustomIdGenerator

  belongs_to :user
  # Asegurar consistencia de totales antes de validar / guardar
  before_validation :clear_distributed_timestamp_if_headers_changed
  before_validation :normalize_numeric_fields
  before_validation :recalculate_totals
  before_create :generate_custom_id

  has_many :purchase_order_items, dependent: :destroy, inverse_of: :purchase_order
  has_many :products, through: :purchase_order_items

  # Direct link by purchase_order_id to allow safe cascade deletes
  has_many :inventories

  accepts_nested_attributes_for :purchase_order_items, allow_destroy: true

  # Allowed currencies for purchase orders
  CURRENCIES = %w[MXN USD EUR JPY GBP].freeze

  validates :order_date, presence: true
  validates :expected_delivery_date, presence: true
  validates :subtotal, presence: true, numericality: { greater_than_or_equal_to: 0 }
  validates :total_order_cost, presence: true, numericality: { greater_than_or_equal_to: 0 }
  validates :shipping_cost, presence: true, numericality: { greater_than_or_equal_to: 0 }
  validates :tax_cost, presence: true, numericality: { greater_than_or_equal_to: 0 }
  validates :other_cost, presence: true, numericality: { greater_than_or_equal_to: 0 }
  validates :currency, inclusion: { in: CURRENCIES }
  validates :status, presence: true, inclusion: { in: ['Pending', 'In Transit', 'Delivered', 'Canceled'] }
  validate :expected_delivery_after_order_date
  validate :actual_delivery_after_expected_delivery

  after_update :update_inventory_status_based_on_order_status
  after_update_commit :enqueue_publication_reconciliation_after_receipt,
                      if: :received_from_in_transit?
  # prepend: debe decidir antes de que dependent: :destroy toque las líneas.
  before_destroy :ensure_inventories_safe_or_cleanup, prepend: true

  def may_be_deleted?
    %w[Delivered Closed].exclude?(status)
  end

  private

  def expected_delivery_after_order_date
    return unless expected_delivery_date.present? && order_date.present? && expected_delivery_date < order_date

    errors.add(:expected_delivery_date, 'must be after the order date')
  end

  public

  # Recalcula y opcionalmente persiste los totales (para ser llamado desde items)
  def recalculate_totals!(persist: true)
    normalize_numeric_fields
    recalculate_totals
    save(validate: false) if persist
    self
  end

  # -------------------- Cálculo de totales (callbacks) --------------------
  def clear_distributed_timestamp_if_headers_changed
    # Si los costos de encabezado cambian y había distribución, invalidarla
    if costs_distributed_at.present? && (
      will_save_change_to_shipping_cost? ||
      will_save_change_to_tax_cost? ||
      will_save_change_to_other_cost?
    )
      self.costs_distributed_at = nil
    end
  end

  def normalize_numeric_fields
    self.shipping_cost = to_decimal(shipping_cost)
    self.tax_cost      = to_decimal(tax_cost)
    self.other_cost    = to_decimal(other_cost)
    self.subtotal      = to_decimal(subtotal)
    self.exchange_rate = to_decimal(exchange_rate.presence || 1)
    self.exchange_rate = 1 if currency == 'MXN'
  end

  def recalculate_totals
    lines = purchase_order_items.reject(&:marked_for_destruction?)

    if lines.present?
      # Subtotal base (solo unit_cost × quantity, sin adicionales)
      base_subtotal = lines.sum do |li|
        qty = li.quantity.to_d
        unit = (li.unit_cost || 0).to_d
        (qty * unit).to_d
      end

      # Subtotal distribuido (con total_line_cost si existe, o calculado con compose)
      distributed_subtotal = lines.sum do |li|
        (li.total_line_cost || begin
          qty = li.quantity.to_d
          unit = (li.unit_compose_cost || li.unit_cost || 0).to_d
          qty * unit
        end).to_d
      end

      # Decisión basada en el timestamp explícito costs_distributed_at
      if costs_distributed_at.present?
        # Costos YA distribuidos en las líneas → NO volver a sumar encabezado
        self.subtotal = distributed_subtotal.round(2)
        self.total_order_cost = subtotal.round(2)
      else
        # Costos NO distribuidos → sumar base + encabezado
        self.subtotal = base_subtotal.round(2)
        self.total_order_cost = (base_subtotal + shipping_cost + tax_cost + other_cost).round(2)
      end

      # Volumen y peso agregados (si los campos de línea existen)
      self.total_volume = lines.sum { |li| li.respond_to?(:total_line_volume) && li.total_line_volume.present? ? li.total_line_volume.to_d : 0 }.round(2)
      self.total_weight = lines.sum { |li| li.respond_to?(:total_line_weight) && li.total_line_weight.present? ? li.total_line_weight.to_d : 0 }.round(2)
    end

    # Total MXN (si la moneda no es MXN aplicar tipo de cambio). Siempre lo recalculamos a partir del total_order_cost actual.
    self.total_cost_mxn = if currency == 'MXN'
                            total_order_cost
                          else
                            (total_order_cost * exchange_rate).round(2)
                          end
  rescue StandardError => e
    Rails.logger.error "[PurchaseOrder#recalculate_totals] #{e.class}: #{e.message}"
  end

  def to_decimal(value)
    BigDecimal(value.to_s)
  rescue ArgumentError, TypeError
    0.to_d
  end

  def actual_delivery_after_expected_delivery
    return if actual_delivery_date.nil? || expected_delivery_date.nil?

    return unless actual_delivery_date < expected_delivery_date

    errors.add(:actual_delivery_date, 'must be after or equal to expected delivery date')
  end

  def generate_custom_id
    self.id = generate_unique_id('PO') if id.blank?
  end

  def update_inventory_status_based_on_order_status
    return unless saved_change_to_status?

    # No sobreescribir estados terminales ni manuales
    terminal = %i[sold reserved damaged lost returned scrap marketing pre_reserved pre_sold]

    scope = Inventory.where(purchase_order_id: id)
    case status
    when 'Delivered'
      product_ids = scope.distinct.pluck(:product_id)
      locked_products = Product.where(id: product_ids).lock.order(:id).to_a
      # Conteo de disponibles ANTES de recibir para detectar resurtidos reales
      # (0 -> positivo). Cuando la recepción pasa por confirm_receipt las piezas
      # ya están available aquí, así que was_zero será falso y la detección real
      # la hace ese controller; esta rama cubre el cambio directo a 'Delivered'.
      prev_available = Inventory.where(product_id: product_ids, status: :available)
                                .group(:product_id).count
      # Lo recibido cae en la ubicación de Recepción (si hay una configurada):
      # así cuenta como stock físico y se puede asignar y enviar sin pasar
      # antes por un estante. Sin Recepción, llega sin ubicación como antes.
      receiving_location_id = InventoryLocation.receiving_location&.id
      # Solo mover a available aquellos que están en tránsito o available
      scope.where(status: :in_transit).update_all(
        status: Inventory.statuses[:available],
        inventory_location_id: receiving_location_id,
        status_changed_at: Time.current,
        updated_at: Time.current
      )
      scope.where(status: :available).update_all(
        status_changed_at: Time.current,
        updated_at: Time.current
      )
      scope.where(status: :pre_reserved).update_all(
        status: Inventory.statuses[:reserved],
        inventory_location_id: receiving_location_id,
        status_changed_at: Time.current,
        updated_at: Time.current
      )
      scope.where(status: :pre_sold).update_all(
        status: Inventory.statuses[:sold],
        status_changed_at: Time.current,
        updated_at: Time.current
      )
      # update_all no corre callbacks: la preventa en espera se atiende aquí,
      # por cualquier camino que lleve a 'Delivered', y antes de detectar el
      # resurtido para que lo apartado no cuente como stock nuevo.
      locked_products.each { |product| Preorders::PreorderAllocator.new(product).call }
      Products::RestockDetector.call(product_ids, prev_available_counts: prev_available) if product_ids.present?
    when 'Pending', 'In Transit'
      product_ids = scope.distinct.pluck(:product_id)
      locked_products = Product.where(id: product_ids).lock.order(:id).to_a
      scope.where(status: %i[available in_transit]).update_all(
        status: Inventory.statuses[:in_transit],
        inventory_location_id: nil,
        status_changed_at: Time.current,
        updated_at: Time.current
      )
      locked_products.each { |product| Preorders::PreorderAllocator.new(product).call }
    when 'Canceled'
      scope.where.not(status: terminal).update_all(
        status: Inventory.statuses[:scrap],
        status_changed_at: Time.current,
        updated_at: Time.current
      )
    end
  end

  def received_from_in_transit?
    saved_change_to_status == ['In Transit', 'Delivered']
  end

  def enqueue_publication_reconciliation_after_receipt
    Products::ReconcilePublicationJob.perform_later
  rescue StandardError => e
    Rails.logger.error(
      '[PurchaseOrder#enqueue_publication_reconciliation_after_receipt] ' \
      "purchase_order_id=#{id} #{e.class}: #{e.message}"
    )
    Rails.error.report(e, handled: true, context: { purchase_order_id: id })
  end
  private :received_from_in_transit?, :enqueue_publication_reconciliation_after_receipt

  # Borrar una compra sólo es seguro si nunca pasó nada con sus piezas. Una
  # pieza comprometida pertenece a un cliente; una retirada o con historial
  # tiene un rastro de auditoría (InventoryEvent, InventoryAssignmentLog) que
  # no se destruye. En esos casos la salida es Cancelar, que las manda a :scrap
  # y conserva el rastro.
  def ensure_inventories_safe_or_cleanup
    scope = Inventory.where(purchase_order_id: id)
    Product.where(id: scope.select(:product_id)).lock.order(:id).load

    committed = scope.where(status: InventorySyncable::COMMITTED_INVENTORY_STATUSES).or(scope.where.not(sale_order_id: nil))
    if committed.exists?
      errors.add(:base, "No se puede eliminar: #{committed.count} pieza(s) están apartadas o vendidas a un cliente.")
      throw :abort
    end

    return destroy_canceled_inventories(scope) if status_in_database == 'Canceled'

    free = scope.where(status: %i[available in_transit])
    with_history = free.where(id: InventoryEvent.select(:inventory_id))
                       .or(free.where(id: InventoryAssignmentLog.select(:inventory_id)))
    if scope.where.not(id: free).exists? || with_history.exists?
      errors.add(:base, 'No se puede eliminar: algunas piezas ya tienen historial (retiradas, ubicadas o con ' \
                        'costos distribuidos). Cancela la orden para retirarlas conservando el historial.')
      throw :abort
    end

    free.delete_all
  end

  # Una compra cancelada es una compra que no sucedió: el admin decide borrarla
  # por completo, piezas e historial incluidos. Sólo un ajuste de inventario la
  # detiene, porque ese ajuste es un movimiento real que quedaría colgando.
  def destroy_canceled_inventories(scope)
    if InventoryAdjustmentEntry.exists?(inventory_id: scope.select(:id))
      errors.add(:base, 'No se puede eliminar: algunas piezas forman parte de un ajuste de inventario.')
      throw :abort
    end

    InventoryEvent.where(inventory_id: scope.select(:id)).delete_all
    InventoryAssignmentLog.where(inventory_id: scope.select(:id)).delete_all
    ActiveStorage::Attachment.where(record_type: 'Inventory', record_id: scope.select(:id)).find_each(&:purge_later)
    scope.delete_all
  end
  private :ensure_inventories_safe_or_cleanup, :destroy_canceled_inventories
end
