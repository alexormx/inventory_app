# frozen_string_literal: true

class SaleOrder < ApplicationRecord
  include CustomIdGenerator
  belongs_to :user

  STATUSES = [
    'Pending',
    'Confirmed',
    'Preparing',
    'In Transit',
    'Delivered',
    'Canceled',
    'Returned'
  ].freeze

  # Estados en los que la orden cuenta como venta realizada: alimentan las
  # métricas de venta (unidades vendidas, ingreso, ranking, panel).
  #
  # 'Pending' queda fuera a propósito: es una orden todavía no confirmada como
  # venta —sin pagar y cancelable— así que sus líneas no son unidades vendidas.
  # 'Canceled' y 'Returned' tampoco cuentan.
  #
  # OJO: esto NO es lo mismo que NON_ACTIVE_TOTAL_STATUSES / active_for_totals.
  # Para el adeudo del cliente una orden Pending SÍ cuenta (el cliente la debe);
  # allí sólo se excluye la cancelada. Son dos conceptos distintos y no deben
  # unificarse.
  ACTIVE_SALE_STATUSES = ['Confirmed', 'Preparing', 'In Transit', 'Delivered'].freeze

  CANONICAL_STATUS = {
    'pending' => 'Pending',
    'confirmed' => 'Confirmed', 'preparing' => 'Preparing', 'in_transit' => 'In Transit',
    'shipped' => 'In Transit', # si llega “shipped”, lo mapeamos a In Transit
    'delivered' => 'Delivered',
    'canceled' => 'Canceled',
    'cancelled' => 'Canceled',
    'returned' => 'Returned'
  }.freeze

  has_many :inventories, class_name: 'Inventory'
  has_many :payments, dependent: :restrict_with_error
  has_one :shipment, dependent: :restrict_with_error
  has_one :order_shipping_address, dependent: :destroy
  # Sin dependent: la FK de email_logs nulifica al borrar el pedido.
  has_many :email_logs
  has_many :sale_order_items, dependent: :destroy
  has_many :products, through: :sale_order_items

  accepts_nested_attributes_for :sale_order_items, allow_destroy: true

  # Autorización de instancia que sólo concede SaleOrders::CancelOrderService.
  # No es un flag global: vive en el objeto que el servicio está cancelando, así
  # que ningún otro camino puede activarla por accidente.
  attr_accessor :cancellation_authorized

  validates :order_date, presence: true
  validates :subtotal, presence: true, numericality: { greater_than_or_equal_to: 0 }
  validates :tax_rate, presence: true, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100 }
  validates :total_tax, presence: true, numericality: { greater_than_or_equal_to: 0 }
  validates :total_order_value, presence: true, numericality: { greater_than_or_equal_to: 0 }
  validates :status, inclusion: { in: STATUSES }
  validates :idempotency_key, uniqueness: { scope: :user_id, allow_nil: true }, if: :idempotency_key?

  # Scope para buscar órdenes por idempotency_key
  scope :by_idempotency_key, ->(key, user) { where(idempotency_key: key, user_id: user.id) }
  validate :ensure_payment_and_shipment_present
  validate :cancellation_must_use_canonical_service
  validates :shipping_cost, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true

  before_validation :set_default_status, on: :create
  before_validation :compute_financials
  before_validation :normalize_status
  before_create :generate_custom_id
  # La liberación de inventario al cancelar vive únicamente en
  # SaleOrders::CancelOrderService. Antes existía aquí un after_update paralelo
  # que soltaba reserved/pre_reserved sin comprobar pagos, envíos ni inventario
  # vendido, y que además dejaba sold_price intacto: dos implementaciones que
  # podían divergir. El guard de status hace que el servicio sea el único camino.
  # Sincronizar estado del shipment cuando la orden pase a Delivered
  after_update :ensure_shipment_status_matches, if: :saved_change_to_status?
  # Sincronizar inventarios reservado<->vendido al alternar Pending/Confirmed
  after_update :sync_inventory_status_for_payment_change, if: :saved_change_to_status?
  before_destroy :ensure_inventories_safe_or_release

  # Actualizar UI (status badge) por Turbo cuando cambie el estado
  after_commit :broadcast_status_change, if: -> { previous_changes.key?('status') }
  # Pending -> Confirmed con la orden saldada es el momento en que el pago
  # queda reconocido. Sólo para órdenes de la tienda (las únicas con
  # idempotency_key): el checkout ya le avisó al cliente al crear la orden.
  after_update_commit :enqueue_payment_confirmation, if: :payment_just_confirmed?

  # Las estadísticas de venta del producto dependen del estado de la orden, no
  # sólo de sus líneas. Sin esto, pasar de Pending a Confirmed dejaba las cifras
  # del producto congeladas hasta que alguien tocara una línea.
  #
  # Sólo se recalcula cuando el estado cruza la frontera activo/inactivo:
  # moverse dentro del conjunto activo (Confirmed -> Preparing -> Delivered) no
  # cambia ninguna suma, y Pending -> Canceled tampoco (ninguno de los dos
  # cuenta), lo que de paso evita duplicar el refresco que ya hace
  # SaleOrders::CancelOrderService.
  #
  # after_commit: si la transición se revierte, las cifras no se tocan.
  after_commit :refresh_product_sales_stats, on: %i[create update], if: :sales_activity_changed?

  # Envío que el cliente eligió en el checkout (snapshot en
  # order_shipping_addresses). Sirve de valor inicial del Shipment del admin:
  # antes se creaba con "Por asignar" y parecía que no se había guardado.
  PICKUP_SHIPPING_CODES = %w[recoger_tienda].freeze

  def requested_shipping_method_name
    order_shipping_address&.shipping_method_name
  end

  def requested_shipment_attributes
    snapshot = order_shipping_address
    return {} unless snapshot

    # Con el costo que ya se cobró: al guardarse, Shipment lo copia a la orden
    # y recalcula; como es el mismo valor el total no cambia, y desde el envío
    # se puede corregir después.
    attrs = { carrier: snapshot.shipping_method_name, shipping_cost: shipping_cost.to_d }
    attrs[:delivery_type] = :personal if PICKUP_SHIPPING_CODES.include?(snapshot.shipping_method)
    attrs
  end

  # Envío pendiente inicial: el del checkout de la tienda, o "Por asignar".
  def initial_shipment_attributes
    { carrier: 'Por asignar', estimated_delivery: (order_date || Time.zone.today) + 7, status: :pending }
      .merge(requested_shipment_attributes)
  end

  def total_paid
    payments.where(status: 'Completed').sum(:amount)
  end

  def fully_paid?
    total_paid >= total_order_value
  end

  # ------ Agregados de volumen y peso ------
  def total_volume_cm3
    sale_order_items.sum { |i| i.volume_cm3.to_d }
  end

  def total_weight_gr
    sale_order_items.sum { |i| i.weight_gr.to_d }
  end

  def payment_just_confirmed?
    previous_changes['status'] == %w[Pending Confirmed] && idempotency_key.present? && fully_paid?
  end

  def enqueue_payment_confirmation
    OrderConfirmationMailer.payment_confirmation(self).deliver_later
  rescue StandardError => e
    Rails.logger.error("[SaleOrder] Could not enqueue payment confirmation for order #{id} (#{e.class})")
  end
  private :payment_just_confirmed?, :enqueue_payment_confirmation

  def update_status_if_fully_paid!
    # Promueve Pending -> Confirmed si está totalmente pagada.
    # Si baja el pago, degrada a Pending desde Confirmed, Preparing o In Transit.
    # Delivered no se degrada automáticamente (requiere acción manual).
    # Órdenes con crédito habilitado NO se degradan (pueden avanzar sin pago completo).
    if fully_paid?
      update!(status: 'Confirmed') if status == 'Pending'
    elsif !credit_allowed? && %w[Confirmed Preparing In\ Transit].include?(status)
      update!(status: 'Pending')
    end
  end

  # --- Scopes para cuentas por cobrar ---
  BALANCE_SQL = <<~SQL.squish
    (COALESCE(sale_orders.total_order_value,0) - (
      SELECT COALESCE(SUM(amount),0)
      FROM payments
      WHERE payments.sale_order_id = sale_orders.id AND payments.status='Completed'
    ))
  SQL

  # Adjunta la columna calculada balance en el SELECT
  scope :with_balance, lambda {
    select("sale_orders.*, #{BALANCE_SQL} AS balance")
  }

  # Estados cuyo valor ya no cuenta como venta activa ni como adeudo cobrable.
  # La orden sigue existiendo y visible en el historial del cliente; lo que se
  # excluye es su aportación a los agregados financieros vivos.
  NON_ACTIVE_TOTAL_STATUSES = ['Canceled'].freeze

  # Estados que no generan adeudo: la cancelada no se cobra y la devuelta ya
  # regresó la mercancía. Su total sigue registrado, pero no es deuda.
  NO_DEBT_STATUSES = %w[Canceled Returned].freeze

  # Saldo que el cliente realmente debe: el de BALANCE_SQL, salvo en órdenes
  # con estado de NO_DEBT_STATUSES.
  BALANCE_DUE_SQL = <<~SQL.squish
    (CASE WHEN sale_orders.status IN (#{NO_DEBT_STATUSES.map { |st| "'#{st}'" }.join(', ')}) THEN 0
          ELSE #{BALANCE_SQL} END)
  SQL

  # Órdenes que sí suman a ventas y adeudo del cliente.
  scope :active_for_totals, -> { where.not(status: NON_ACTIVE_TOTAL_STATUSES) }

  # Filtra órdenes con balance > 0 (cuentas por cobrar abiertas).
  # Canceladas y devueltas quedan fuera: su saldo ya no es cobrable aunque
  # total_order_value siga registrado y no haya pagos que lo compensen.
  scope :open_receivables, lambda {
    where.not(status: NO_DEBT_STATUSES).where(Arel.sql("#{BALANCE_SQL} > 0"))
  }

  # Ordena por due_date con NULLS LAST y luego por created_at DESC, portable entre motores
  scope :ordered_due_date_recent, lambda {
    if ActiveRecord::Base.connection.adapter_name.downcase.include?('postgres')
      order(Arel.sql('due_date NULLS LAST, created_at DESC'))
    else
      order(Arel.sql('CASE WHEN due_date IS NULL THEN 1 ELSE 0 END, due_date ASC, created_at DESC'))
    end
  }

  # Devuelve el balance ya cargado por with_balance o lo calcula on-the-fly
  def balance
    if has_attribute?(:balance) && self[:balance]
      self[:balance].to_d
    else
      (total_order_value || 0).to_d - payments.where(status: 'Completed').sum(:amount).to_d
    end
  end

  # Lo que el cliente debe de esta orden; cero si está cancelada o devuelta.
  # Usar éste y no `balance` para mostrar o filtrar adeudo.
  def balance_due
    NO_DEBT_STATUSES.include?(status) ? 0.to_d : balance
  end

  # Snapshot de totales calculados dinámicamente (sin mutar atributos)
  def compute_dynamic_totals
    return { subtotal: 0.to_d, tax: 0.to_d, total: 0.to_d } unless sale_order_items.exists?

    sub = sale_order_items.sum(Arel.sql(SaleOrderItem::LINE_REVENUE_SQL)).to_d
    rate = (tax_rate || 0).to_d
    disc = (discount || 0).to_d
    ship = (shipping_cost || 0).to_d
    tax = (sub * (rate / 100)).round(2)
    total = (sub + tax + ship - disc).round(2)
    { subtotal: sub, tax: tax, total: total }
  end

  # --- Gestión de notas de reserva pendiente ---
  # Usadas por InventorySyncable y AutoAssignInventoryService para
  # mantener sincronizadas las notas "🛑 Producto..." en la orden.

  # Agrega o actualiza una nota de faltante de inventario para una línea.
  def upsert_pending_note(sale_order_item, shortfall)
    product = sale_order_item.product
    prefix = reservation_note_prefix(product, sale_order_item)
    new_line = "#{prefix} cliente pidió #{sale_order_item.quantity}, solo reservados #{sale_order_item.quantity - shortfall}"

    existing_lines = notes.to_s.split("\n")
    filtered = existing_lines.reject { |line| line.start_with?(prefix) }
    filtered << new_line
    update!(notes: filtered.join("\n"))
  end

  # Líneas que aún no tienen todas sus piezas físicas asignadas (incluye lo
  # que espera en preventa o backorder): [[línea, faltantes], ...].
  def lines_missing_pieces
    assigned = Inventory.where(sale_order_item_id: sale_order_items.select(:id))
                        .group(:sale_order_item_id).count
    sale_order_items.includes(:product).sort_by(&:id).filter_map do |line|
      missing = line.quantity.to_i - assigned[line.id].to_i
      [line, missing] if missing.positive?
    end
  end

  # Elimina la nota de faltante para una línea cuando el inventario está completo.
  def remove_pending_note_for(sale_order_item)
    product = sale_order_item.product
    prefix = reservation_note_prefix(product, sale_order_item)

    updated = notes.to_s.split("\n").reject { |line| line.start_with?(prefix) }
    update!(notes: updated.join("\n"))
  end

  # Agrega/actualiza una alerta cuando se asignan piezas sin ubicación física,
  # que podrían ser difíciles de localizar al momento de surtir la orden.
  def upsert_location_warning_note(sale_order_item, count_without_location)
    prefix = location_warning_note_prefix(sale_order_item)
    new_line = "#{prefix} #{count_without_location} pieza(s) asignada(s) sin ubicación física; podría ser difícil localizarla(s)."

    existing_lines = notes.to_s.split("\n")
    filtered = existing_lines.reject { |line| line.start_with?(prefix) }
    filtered << new_line
    update!(notes: filtered.join("\n"))
  end

  # Elimina la alerta de ubicación cuando todas las piezas asignadas ya tienen ubicación.
  def remove_location_warning_note_for(sale_order_item)
    prefix = location_warning_note_prefix(sale_order_item)

    updated = notes.to_s.split("\n").reject { |line| line.start_with?(prefix) }
    update!(notes: updated.join("\n"))
  end

  # Recalcula subtotal a partir de las líneas y vuelve a calcular impuestos y total.
  # Úsalo cuando cambien items, tax_rate, discount o shipping_cost.
  # public porque es llamado desde Shipment y SaleOrderItem callbacks.
  def recalculate_totals!(persist: true)
    return self unless sale_order_items.exists?

    sub = sale_order_items.sum(Arel.sql(SaleOrderItem::LINE_REVENUE_SQL))
    self.subtotal = sub.to_d.round(2)
    compute_financials
    save(validate: false) if persist
    self
  end

  private

  def reservation_note_prefix(product, sale_order_item)
    line_id = sale_order_item.id || sale_order_item.object_id
    "🛑 Producto #{product.product_name} (#{product.product_sku}), línea #{line_id}:"
  end

  def location_warning_note_prefix(sale_order_item)
    product = sale_order_item.product
    line_id = sale_order_item.id || sale_order_item.object_id
    "⚠️ Ubicación #{product.product_name}, línea #{line_id}:"
  end

  # ¿Esta orden está autorizada para usar crédito?
  def credit_allowed?
    (user.respond_to?(:credit_enabled) && user.credit_enabled) || credit_override
  end

  def ensure_payment_and_shipment_present
    # Solo validar al transicionar a un estado que exige pago/envío.
    # En updates: will_save_change_to_status? detecta transiciones pendientes.
    # No aplica en creates (set_default_status maneja el estado inicial).
    return if new_record?
    return unless will_save_change_to_status?

    case status
    when 'Confirmed'
      errors.add(:payment, 'must exist to confirm the order') unless total_order_value.to_f == 0.0 || payments.any? || credit_allowed?
    when 'Preparing'
      # Para preparar paquete, debe estar pagada (o tener crédito) y tener shipment (auto-creado)
      errors.add(:payment, 'must exist to prepare the order') unless total_order_value.to_f == 0.0 || payments.any? || credit_allowed?
      errors.add(:shipment, 'must exist to prepare the order') if shipment.blank?
    when 'Shipped'
      # Para marcar como Shipped requerimos pago (o crédito) y envío existente
      errors.add(:payment, 'must exist to ship the order') unless total_order_value.to_f == 0.0 || payments.any? || credit_allowed?
      errors.add(:shipment, 'must exist to ship the order') if shipment.blank?
    when 'In Transit'
      # Permitir 'In Transit' sin exigir pago, pero debe existir shipment
      errors.add(:shipment, 'must exist to set in transit') if shipment.blank?
    when 'Delivered'
      # Si no hay crédito, exigir pago; si hay crédito, permitir sin pago
      errors.add(:payment, 'must exist to deliver the order') if !credit_allowed? && !(total_order_value.to_f == 0.0 || payments.any?)
      errors.add(:shipment, 'must exist to deliver the order') if shipment.blank?
    end
  end

  def generate_custom_id
    self.id = generate_unique_id('SO') if id.blank?
  end

  def set_default_status
    self.status ||= 'Pending'
  end

  # Calcula impuestos y total a partir de subtotal, tax_rate y discount.
  # Se ejecuta antes de validar para garantizar consistencia aunque el front no lo envíe.
  def compute_financials
    # Prevenir recursión infinita
    return if @computing_financials

    @computing_financials = true

    begin
      sub = (subtotal || 0).to_d
      rate = (tax_rate || 0).to_d
      disc = (discount || 0).to_d
      ship = (shipping_cost || 0).to_d
      if sub.zero? && rate.zero? && disc.zero? && ship.zero?
        if (total_order_value.nil? || total_order_value.to_d.zero?) && sale_order_items.loaded? ? sale_order_items.any? : sale_order_items.exists?
          recalculate_totals!(persist: false)
        end
        return if total_tax.present? && total_order_value.present?
      end
      self.total_tax = (sub * (rate / 100)).round(2)
      self.total_order_value = (sub + total_tax.to_d + ship - disc).round(2)
    ensure
      @computing_financials = false
    end
  end

  # Bloquea si hay vendidos; si todo está reservado, libera y permite borrar.
  def ensure_inventories_safe_or_release
    sold = inventories.where(status: %w[sold])
    if sold.exists?
      errors.add(:base, "No se puede eliminar: hay #{sold.count} artículo(s) vendidos en esta orden.")
      throw :abort
    end

    inventories.where(status: :reserved).update_all(release_inventory_attributes)
    inventories.where(status: %w[pre_reserved pre_sold]).update_all(release_incoming_inventory_attributes)
  end

  # Cancelar una orden viva exige el flujo canónico, que valida pagos, envíos e
  # inventario vendido antes de tocar nada. Un registro nuevo se puede importar
  # ya cancelado: todavía no tiene inventario ni pagos que proteger.
  def cancellation_must_use_canonical_service
    return if new_record?
    return unless will_save_change_to_status?
    return unless status == 'Canceled'
    return if cancellation_authorized

    errors.add(
      :status,
      'sólo puede cambiar a "Canceled" mediante SaleOrders::CancelOrderService; usa la acción Cancelar de la orden'
    )
  end

  def release_inventory_attributes
    attrs = {
      status: Inventory.statuses[:available],
      sale_order_id: nil,
      status_changed_at: Time.current,
      updated_at: Time.current
    }
    attrs[:sale_order_item_id] = nil if Inventory.column_names.include?('sale_order_item_id')
    attrs
  end

  def release_incoming_inventory_attributes
    release_inventory_attributes.merge(status: Inventory.statuses[:in_transit])
  end

  def ensure_shipment_status_matches
    return unless status == 'Delivered'

    # Si está en Preparing o In Transit, no forzamos el shipment a delivered

    # Si existe shipment, forzamos su estado a delivered (usa el enum como símbolo)
    if shipment.present?
      begin
        shipment.update!(status: :delivered)
      rescue StandardError
        # no queremos que un fallo en el shipment impida otras actualizaciones
        Rails.logger.error('Failed to sync shipment status for SaleOrder ')
      end
    else
      # Crear un shipment por defecto si no existe, usando valores seguros
      begin
        order_base = order_date || Time.zone.today
        est = order_base + 20
        create_shipment!(
          tracking_number: 'A00000000MX',
          carrier: 'Local',
          estimated_delivery: est,
          actual_delivery: est,
          status: Shipment.statuses[:delivered]
        )
      rescue StandardError
        Rails.logger.error('Failed to create default shipment for SaleOrder ')
      end
    end

    # Asignar due_date si se permite crédito y aún no está definido
    return unless credit_allowed? && due_date.blank?

    base = shipment&.actual_delivery || shipment&.estimated_delivery || order_date || Time.zone.today
    days = case (credit_terms || user&.default_credit_terms || 'none').to_s
           when 'net15' then 15
           when 'net30' then 30
           when 'net45' then 45
           else 0
           end
    update_column(:due_date, base + days) if days.positive?
  end

  # Cambiar inventarios cuando la orden se confirma (pago completo) o se regresa a pendiente
  def sync_inventory_status_for_payment_change
    previous, current = saved_change_to_status
    # Cubrimos transiciones entre Pending, Confirmed y Delivered para sincronizar sold/reserved y pre_*.
    # Transiciones que promueven inventario a sold:
    #   Pending->Confirmed, Confirmed->Preparing, Preparing->In Transit,
    #   *->Delivered (catch-all para saltos)
    promote = [
      %w[Pending Confirmed], %w[Confirmed Preparing], ['Preparing', 'In Transit'],
      %w[Confirmed Delivered], %w[Pending Delivered], %w[Preparing Delivered],
      ['In Transit', 'Delivered'], ['Confirmed', 'In Transit']
    ]
    # Transiciones que revierten inventario a reserved:
    demote = [
      %w[Confirmed Pending], %w[Preparing Pending], %w[Preparing Confirmed],
      ['In Transit', 'Pending'], ['In Transit', 'Preparing'],
      %w[Delivered Confirmed], %w[Delivered Pending], %w[Delivered Preparing],
      ['Delivered', 'In Transit'], ['In Transit', 'Confirmed']
    ]

    if promote.include?([previous, current])
      inventories.where(status: [:reserved]).update_all(status: Inventory.statuses[:sold], status_changed_at: Time.current, updated_at: Time.current)
      inventories.where(status: [:pre_reserved]).update_all(status: Inventory.statuses[:pre_sold], status_changed_at: Time.current, updated_at: Time.current)
    elsif demote.include?([previous, current])
      inventories.where(status: [:sold]).update_all(status: Inventory.statuses[:reserved], status_changed_at: Time.current, updated_at: Time.current)
      inventories.where(status: [:pre_sold]).update_all(status: Inventory.statuses[:pre_reserved], status_changed_at: Time.current, updated_at: Time.current)
    end
    # Otras transiciones no afectan inventario

    # Broadcast Turbo Stream para refrescar la tabla y totales (si la vista está abierta)
    begin
      Turbo::StreamsChannel.broadcast_replace_to(
        ['sale_order', id],
        target: 'sale_order_items',
        partial: 'admin/sale_orders/items_table',
        locals: { sale_order: self }
      )
    rescue StandardError => e
      Rails.logger.error "[SaleOrder#sync_inventory_status_for_payment_change] Broadcast error: #{e.message}"
    end
  end

  def broadcast_status_change
    # Actualiza en vivo el badge dentro del frame con id "sale_order_status"
    Turbo::StreamsChannel.broadcast_update_to(
      ['sale_order', id],
      target: 'sale_order_status',
      partial: 'admin/sale_orders/status_badge',
      locals: { sale_order: self }
    )
  rescue StandardError => e
    Rails.logger.error "[SaleOrder#broadcast_status_change] #{e.class}: #{e.message}"
  end

  # ¿La transición cambió si esta orden cuenta como venta? Sólo entonces hay
  # algo que recalcular.
  def sales_activity_changed?
    status_change = previous_changes['status']
    return false if status_change.blank?

    was_active, is_active = status_change.map { |value| ACTIVE_SALE_STATUSES.include?(value) }
    was_active != is_active
  end

  def refresh_product_sales_stats
    product_ids = sale_order_items.distinct.pluck(:product_id).compact
    return if product_ids.empty?

    Product.where(id: product_ids).find_each do |product|
      Products::UpdateStatsService.new(product).call
    end
  rescue StandardError => e
    Rails.logger.error "[SaleOrder#refresh_product_sales_stats] order_id=#{id} #{e.class}: #{e.message}"
  end

  def normalize_status
    return if status.blank?

    key = status.to_s.strip.downcase.tr(' ', '_')
    self.status = CANONICAL_STATUS[key] || status
  end
end
