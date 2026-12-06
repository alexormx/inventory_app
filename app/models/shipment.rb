# frozen_string_literal: true

class Shipment < ApplicationRecord
  belongs_to :sale_order, primary_key: 'id'

  # tracking_number es opcional: hay paqueterías (ej. SEPOMEX) que no entregan
  # número de rastreo hasta el momento de drop-off. Se puede agregar después.
  validates :carrier, presence: true
  validates :estimated_delivery, presence: true
  validates :shipping_cost, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true

  # Use the custom DateValidator
  validates :actual_delivery, date: { after_or_equal_to: :estimated_delivery, allow_blank: true }
  validate :actual_not_before_estimated

  # Las pantallas del admin encienden require_assigned_pieces: enviar o entregar
  # una orden con líneas sin pieza asignada deja el inventario diciendo que la
  # pieza sigue en bodega. Sólo pasa si el admin lo confirma a mano
  # (allow_missing_pieces). La API de importación de históricos no lo enciende.
  attr_accessor :require_assigned_pieces, :allow_missing_pieces

  validate :pieces_assigned_before_dispatch, if: :dispatch_check_required?

  # Al capturar (o corregir) la guía de un pedido de la tienda, el cliente
  # recibe el número para rastrearlo. Pedidos del admin o importados por API
  # (sin idempotency_key) no avisan: los históricos traen guía de relleno.
  # La decisión se toma antes de guardar: al marcar entregado, la orden vuelve
  # a guardar este mismo envío (after_update) y eso vacía saved_changes antes
  # del commit.
  before_save :note_tracking_email
  before_update :update_last_status_change
  after_update :sync_sale_order_status_from_shipment, if: :saved_change_to_status?
  after_save :update_sale_order_totals_if_shipping_changed
  after_rollback { @tracking_email_corrected = nil }
  after_commit :enqueue_tracking_email, on: %i[create update], if: -> { !@tracking_email_corrected.nil? }

  enum :status, { pending: 0, shipped: 1, delivered: 2, canceled: 3, returned: 4 }, default: :pending
  enum :delivery_type, { courier: 0, personal: 1 }, default: :courier, prefix: :delivery

  def dispatch_check_required?
    ActiveModel::Type::Boolean.new.cast(require_assigned_pieces) &&
      !ActiveModel::Type::Boolean.new.cast(allow_missing_pieces) &&
      (new_record? || will_save_change_to_status?) && (shipped? || delivered?)
  end

  private

  # Deja en @tracking_email_corrected true/false si toca avisar (nil si no).
  # Un guardado posterior sin cambio de guía no borra una decisión pendiente.
  def note_tracking_email
    return unless will_save_change_to_tracking_number?

    before, after = tracking_number_change_to_be_saved.map { |v| v.to_s.strip }
    due = after.present? && after != before && !delivery_personal? && sale_order&.idempotency_key.present?
    @tracking_email_corrected = due ? before.present? : nil
  end

  def enqueue_tracking_email
    corrected = @tracking_email_corrected
    @tracking_email_corrected = nil
    OrderConfirmationMailer.shipment_tracking(sale_order, corrected: corrected).deliver_later
  rescue StandardError => e
    Rails.logger.error("[Shipment] Could not enqueue tracking email for order #{sale_order_id} (#{e.class})")
  end

  def pieces_assigned_before_dispatch
    missing = sale_order&.lines_missing_pieces.to_a
    return if missing.empty?

    detail = missing.map { |line, count| "#{line.product&.product_name} (#{count})" }.join(', ')
    errors.add(:base, "Faltan piezas por asignar en el inventario: #{detail}. " \
                      'Asígnalas antes de enviar, o marca "Enviar de todos modos" para confirmar.')
  end

  def update_last_status_change
    # En before_update usamos will_save_change_to_* para detectar cambios pendientes
    return unless will_save_change_to_status?

    self.last_update = Time.current
  end

  def actual_not_before_estimated
    return if actual_delivery.blank? || estimated_delivery.blank?

    return unless actual_delivery < estimated_delivery

    errors.add(:actual_delivery, 'no puede ser anterior a la fecha estimada')
  end

  def update_sale_order_totals_if_shipping_changed
    return unless saved_change_to_shipping_cost?

    sale_order.update!(shipping_cost: shipping_cost)
    sale_order.recalculate_totals!
  end

  # Cuando el estado del Shipment cambia, sincronizamos el SaleOrder relacionado
  def sync_sale_order_status_from_shipment
    so = sale_order
    return unless so

    current = status.to_s
    begin
      case current
      when 'pending'
        # Si el envío se regresa a pendiente:
        # - Si la orden está In Transit, retroceder a Preparing
        # - Si está en Preparing, mantener
        # - Si está pagada, a Confirmed; en otro caso, a Pending
        if so.status == 'In Transit'
          so.update!(status: 'Preparing')
        elsif so.status == 'Preparing'
          # mantener
        else
          desired = so.fully_paid? ? 'Confirmed' : 'Pending'
          so.update!(status: desired) unless so.status == desired
        end
      when 'shipped'
        # Transicionar a In Transit solo si está en Preparing o Confirmed
        credit_allowed = (so.user.respond_to?(:credit_enabled) && so.user.credit_enabled) || so.credit_override
        if so.fully_paid? || credit_allowed
          so.update!(status: 'In Transit') if %w[Preparing Confirmed].include?(so.status)
        else
          update_column(:status, Shipment.statuses[:pending])
          Rails.logger.warn "[Shipment#sync] Blocked shipped without payment or credit (sale_order_id=#{so.id})"
        end
      when 'delivered'
        credit_allowed = (so.user.respond_to?(:credit_enabled) && so.user.credit_enabled) || so.credit_override
        if so.fully_paid? || credit_allowed
          so.update!(status: 'Delivered') unless so.status == 'Delivered'
        else
          update_column(:status, Shipment.statuses[:shipped])
          Rails.logger.warn "[Shipment#sync] Blocked delivered without payment or credit (sale_order_id=#{so.id})"
        end
      when 'canceled'
        # Cancelar el envío no puede cancelar la orden por la vía rápida: pasa por
        # el flujo canónico y, si éste lo rechaza, la orden queda como estaba.
        unless %w[Delivered Canceled].include?(so.status)
          begin
            SaleOrders::CancelOrderService.new(so).call
          rescue SaleOrders::CancelOrderService::CancellationBlocked => e
            Rails.logger.warn "[Shipment#sync] Cancelación bloqueada para sale_order_id=#{so.id}: #{e.message}"
          end
        end
      when 'returned'
        so.update!(status: 'Returned') unless so.status == 'Returned'
      end
    rescue StandardError => e
      Rails.logger.error "[Shipment#sync_sale_order_status_from_shipment] #{e.class}: #{e.message} (sale_order_id=#{so.id})"
    end
  end
end
