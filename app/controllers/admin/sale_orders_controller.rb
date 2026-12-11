# frozen_string_literal: true

# app/controllers/admin/sale_orders_controller.rb
module Admin
  class SaleOrdersController < ApplicationController
    before_action :authenticate_user!
    before_action :authorize_admin!
    before_action :set_sale_order, only: %i[show edit update destroy summary cancel prepare swap_piece ship deliver
                                            personal_deliver place_missing_in_receiving]
    before_action :load_counts, only: [:index]

    PER_PAGE = 20

    def index
      params[:status] ||= params[:current_status]
      @status_filter = params[:status].presence
      @q = params[:q].to_s.strip
      @due_filter = %w[1 true yes on].include?(params[:due].to_s)

      scope = build_base_scope
      scope = apply_sorting(scope)
      scope = apply_filters(scope)

      @export_sale_orders = scope
      @sale_orders = scope.page(params[:page]).per(PER_PAGE)

      build_status_counts(scope)

      respond_to do |format|
        format.html
        format.csv { send_data csv_for_sale_orders(@export_sale_orders), filename: "sale_orders-#{Time.current.strftime('%Y%m%d-%H%M')}.csv" }
        format.any { head :not_acceptable }
      end
    end

    def show; end

    def new
      @sale_order = SaleOrder.new(order_date: Time.zone.today)
    end

    def edit; end

    def create
      @sale_order = SaleOrder.new(sale_order_params)
      return render(:new, status: :unprocessable_entity) if inventory_warnings_pending?

      if @sale_order.save
        SaleOrders::QueueShortageAsPreorders.call(@sale_order)
        @sale_order.update_status_if_fully_paid!
        redirect_to admin_sale_order_path(@sale_order), notice: 'Orden de venta creada.'
      else
        Rails.logger.error(@sale_order.errors.full_messages)
        render :new, status: :unprocessable_entity
      end
    end

    def update
      @sale_order = SaleOrder.find(params[:id])

      # La edición genérica no cancela: cancelar exige el flujo con validaciones
      # de pago, envío e inventario. El modelo también lo impide, pero aquí lo
      # redirigimos para dar una instrucción clara en vez de un error de validación.
      if cancellation_requested? && @sale_order.status != 'Canceled'
        return redirect_to admin_sale_order_path(@sale_order),
                           alert: 'Para cancelar la orden usa la acción Cancelar; el estado no se cambia desde la edición general.'
      end

      @sale_order.assign_attributes(sale_order_params)
      return render(:edit, status: :unprocessable_entity) if inventory_warnings_pending?

      if @sale_order.save
        SaleOrders::QueueShortageAsPreorders.call(@sale_order)
        @sale_order.update_status_if_fully_paid!
        redirect_to admin_sale_order_path(@sale_order), notice: 'Orden de venta actualizada.'
      else
        flash.now[:alert] = 'Hubo errores al guardar la orden de venta.'
        render :edit, status: :unprocessable_entity
      end
    rescue ActiveRecord::RecordNotDestroyed => e
      failed_item = e.record
      error_msg = failed_item&.errors&.full_messages&.join(', ') ||
                  'No se puede eliminar una línea con inventario vendido'
      flash.now[:alert] = error_msg
      @sale_order.reload
      render :edit, status: :unprocessable_entity
    rescue ActiveRecord::StatementInvalid => e
      Rails.logger.error("[SaleOrdersController#update] StatementInvalid al actualizar SO #{@sale_order&.id}: #{e.class} - #{e.message}")
      flash.now[:alert] = 'No se pudo eliminar la pieza porque tiene registros relacionados de auditoría/asignación. Refresca la orden e intenta nuevamente.'
      @sale_order.reload
      render :edit, status: :unprocessable_entity
    rescue ActiveModel::UnknownAttributeError => e
      Rails.logger.error("[SaleOrdersController#update] UnknownAttributeError al actualizar SO #{@sale_order&.id}: #{e.class} - #{e.message}")
      flash.now[:alert] = 'No se pudo eliminar la pieza por una discrepancia de esquema. Verifica migraciones pendientes en producción.'
      @sale_order.reload
      render :edit, status: :unprocessable_entity
    end

    # Solo pedidos en blanco (SaleOrders::DestroyBlankOrder). Los que tienen
    # productos, inventario o pagos se cancelan para conservar el historial.
    def destroy
      result = SaleOrders::DestroyBlankOrder.call(@sale_order)
      if result.success?
        redirect_to admin_sale_orders_path, notice: "Orden #{@sale_order.id} eliminada."
      else
        redirect_to admin_sale_order_path(@sale_order),
                    alert: "No se puede eliminar: #{result.reasons.to_sentence}. Usa Cancelar para conservar el historial."
      end
    end

    def cancel
      SaleOrders::CancelOrderService.new(@sale_order).call
      redirect_to admin_sale_order_path(@sale_order),
                  notice: 'Orden cancelada. Se liberó únicamente el inventario reservado; no se modificaron pagos.'
    rescue SaleOrders::CancelOrderService::CancellationBlocked => e
      redirect_to admin_sale_order_path(@sale_order),
                  alert: e.message
    rescue StandardError => e
      Rails.logger.error("[Admin::SaleOrdersController#cancel] order_id=#{@sale_order&.id} #{e.class}")
      redirect_to admin_sale_order_path(@sale_order),
                  alert: 'No se pudo cancelar la orden. No se modificó el inventario; solicita una revisión administrativa.'
    end

    def summary
      @order = @sale_order
      render 'orders/summary'
    end

    # GET /admin/sale_orders/:id/prepare
    # Muestra la vista de picking: piezas agrupadas por ubicación para preparar el paquete.
    # Transiciona Confirmed → Preparing y auto-crea shipment si no existe.
    # Un pedido Pending (sin pagar) solo se "separa": se marca la fecha y se
    # muestra el picking, sin cambiar estado ni crear envío; despachar sigue
    # requiriendo el pago.
    def prepare
      unless %w[Pending Confirmed Preparing].include?(@sale_order.status)
        redirect_to admin_sale_order_path(@sale_order),
                    alert: "Solo se puede preparar una orden Confirmada. Estado actual: #{@sale_order.status}" and return
      end

      # Verificar que todas las piezas de inventario estén en bodega (no en tránsito del proveedor)
      in_transit_pieces = @sale_order.inventories.where(status: %i[pre_reserved pre_sold in_transit])
      if in_transit_pieces.exists?
        redirect_to admin_sale_order_path(@sale_order),
                    alert: "No se puede preparar: #{in_transit_pieces.count} pieza(s) aún en tránsito del proveedor. Espera a que lleguen al almacén." and return
      end

      @set_aside_mode = @sale_order.status == 'Pending'
      if @set_aside_mode
        @sale_order.update_column(:set_aside_at, Time.current) if @sale_order.set_aside_at.blank?
        load_picking_inventories
        return
      end

      # Auto-crear shipment en pending si no existe
      if @sale_order.shipment.blank?
        @sale_order.create_shipment!(@sale_order.initial_shipment_attributes)
        @sale_order.reload
      end

      # Transicionar a Preparing si está en Confirmed
      @sale_order.update!(status: 'Preparing') if @sale_order.status == 'Confirmed'

      load_picking_inventories
    end

    # POST /admin/sale_orders/:id/swap_piece
    # Cambia una pieza sin ubicación por otra igual que sí está ubicada.
    def swap_piece
      replacement = SaleOrders::SwapPieceForLocated.call(sale_order: @sale_order, inventory_id: params[:inventory_id],
                                                         replacement_id: params[:replacement_id])
      redirect_to swap_return_path,
                  notice: "Pieza ##{params[:inventory_id]} cambiada por ##{replacement.id} " \
                          "(#{replacement.inventory_location&.full_path})."
    rescue SaleOrders::SwapPieceForLocated::Error => e
      redirect_to swap_return_path, alert: e.message
    end

    # POST /admin/sale_orders/:id/ship
    # Marca el envío como shipped y transiciona Preparing → In Transit
    def ship
      unless @sale_order.status == 'Preparing'
        redirect_to admin_sale_order_path(@sale_order),
                    alert: "Solo se puede despachar una orden en Preparación. Estado actual: #{@sale_order.status}" and return
      end

      shipment = @sale_order.shipment
      redirect_to admin_sale_order_path(@sale_order), alert: 'No hay envío asignado.' and return unless shipment

      # Actualizar tracking y carrier si se proporcionan
      ship_attrs = {}
      ship_attrs[:tracking_number] = params[:tracking_number] if params[:tracking_number].present?
      ship_attrs[:carrier] = params[:carrier] if params[:carrier].present?
      ship_attrs[:status] = :shipped
      ship_attrs.merge!(dispatch_check_attrs)

      if shipment.update(ship_attrs)
        # El callback sync_sale_order_status_from_shipment se encarga de: Preparing → In Transit
        @sale_order.reload
        redirect_to admin_sale_order_path(@sale_order),
                    notice: 'Paquete despachado. Orden en tránsito.'
      else
        redirect_to prepare_admin_sale_order_path(@sale_order),
                    alert: "Error al despachar: #{shipment.errors.full_messages.join(', ')}"
      end
    end

    # POST /admin/sale_orders/:id/deliver
    # Marca el envío como delivered y transiciona In Transit → Delivered
    def deliver
      unless @sale_order.status == 'In Transit'
        redirect_to admin_sale_order_path(@sale_order),
                    alert: "Solo se puede marcar como entregada una orden en tránsito. Estado actual: #{@sale_order.status}" and return
      end

      shipment = @sale_order.shipment
      redirect_to admin_sale_order_path(@sale_order), alert: 'No hay envío asignado.' and return unless shipment

      if shipment.update(status: :delivered, **dispatch_check_attrs)
        # El callback sync_sale_order_status_from_shipment se encarga de: In Transit → Delivered
        @sale_order.reload
        redirect_to admin_sale_order_path(@sale_order),
                    notice: 'Orden marcada como entregada.'
      else
        redirect_to admin_sale_order_path(@sale_order),
                    alert: "Error al marcar como entregada: #{shipment.errors.full_messages.join(', ')}"
      end
    end

    # POST /admin/sale_orders/:id/personal_deliver
    # Las piezas sin ubicación que faltan en la orden están físicamente a la mano
    # (en la mesa): ubicarlas en Recepción y asignarlas a la orden.
    def place_missing_in_receiving
      result = SaleOrders::PlaceMissingPiecesInReceiving.call(@sale_order, actor: current_user)
      message = if result.placed.zero?
                  'No había piezas sin ubicación que mover para esta orden.'
                else
                  "#{result.placed} pieza(s) ubicadas en Recepción y asignadas a la orden."
                end
      message += " Aún faltan #{result.still_missing}." if result.still_missing.positive?
      redirect_back fallback_location: admin_sale_order_path(@sale_order),
                    (result.still_missing.positive? ? :alert : :notice) => message
    rescue SaleOrders::PlaceMissingPiecesInReceiving::Error => e
      redirect_back fallback_location: admin_sale_order_path(@sale_order), alert: e.message
    end

    # Entrega en mano: salta el paso de envío por paquetería.
    # Transiciona Preparing → Delivered y marca el shipment como personal/delivered.
    def personal_deliver
      unless @sale_order.status == 'Preparing'
        redirect_to admin_sale_order_path(@sale_order),
                    alert: "Solo se puede entregar personalmente una orden en Preparación. Estado actual: #{@sale_order.status}" and return
      end

      credit_allowed = (@sale_order.user.respond_to?(:credit_enabled) && @sale_order.user.credit_enabled) || @sale_order.credit_override
      unless @sale_order.total_order_value.to_f.zero? || @sale_order.payments.any? || credit_allowed
        redirect_to admin_sale_order_path(@sale_order),
                    alert: 'No se puede entregar: la orden no está pagada y el cliente no tiene crédito.' and return
      end

      today = Time.zone.today
      shipment = @sale_order.shipment
      if shipment.blank?
        shipment = @sale_order.create_shipment!(
          carrier: 'Entrega Personal',
          estimated_delivery: today,
          status: :pending,
          delivery_type: :personal
        )
        @sale_order.reload
      end

      attrs = {
        delivery_type: :personal,
        carrier: 'Entrega Personal',
        tracking_number: nil,
        actual_delivery: today,
        status: :delivered,
        **dispatch_check_attrs
      }
      attrs[:estimated_delivery] = today if shipment.estimated_delivery && shipment.estimated_delivery > today

      if shipment.update(attrs)
        # El callback sync_sale_order_status_from_shipment se encarga de: Preparing → Delivered
        @sale_order.reload
        redirect_to admin_sale_order_path(@sale_order),
                    notice: 'Orden entregada personalmente.'
      else
        redirect_to admin_sale_order_path(@sale_order),
                    alert: "Error al registrar entrega personal: #{shipment.errors.full_messages.join(', ')}"
      end
    end

    private

    def swap_return_path
      params[:return_to] == 'prepare' ? prepare_admin_sale_order_path(@sale_order) : admin_sale_order_path(@sale_order)
    end

    # Piezas de la vista de picking, agrupadas por ubicación; pre-carga las
    # imágenes para evitar N+1 en los thumbnails.
    def load_picking_inventories
      @inventories = @sale_order.inventories
                                .includes(:inventory_location, product: { product_images_attachments: :blob })
                                .where(status: %i[reserved sold pre_reserved pre_sold])
                                .order(:inventory_location_id, :id)
      @grouped = @inventories.group_by { |inv| inv.inventory_location&.full_path || 'Sin ubicación' }
    end

    def set_sale_order
      @sale_order = SaleOrder.find(params[:id])
    end

    # Despachar/entregar desde el admin exige piezas asignadas, salvo que el
    # admin marque "Enviar de todos modos" (Shipment#pieces_assigned_before_dispatch).
    def dispatch_check_attrs
      { require_assigned_pieces: true, allow_missing_pieces: params[:allow_missing_pieces] == '1' }
    end

    # Contempla el alias en minúsculas porque SaleOrder#normalize_status lo
    # convierte en 'Canceled' antes de validar.
    # Piezas sin ubicación o de otra condición: el admin las ve y confirma
    # antes de guardar (SaleOrders::InventoryWarnings). Sin confirmación no
    # se guarda nada y el formulario vuelve con lo capturado.
    def inventory_warnings_pending?
      return false if params[:confirm_inventory_warnings] == '1'

      @inventory_warnings = SaleOrders::InventoryWarnings.call(@sale_order)
      @inventory_warnings.any?
    end

    def cancellation_requested?
      requested = params.dig(:sale_order, :status).to_s.strip
      return false if requested.blank?

      SaleOrder::CANONICAL_STATUS[requested.downcase.tr(' ', '_')] == 'Canceled' || requested == 'Canceled'
    end

    def sale_order_params
      params.expect(
        sale_order: [:user_id, :order_date, :subtotal, :tax_rate,
                     :total_tax, :total_order_value, :discount,
                     :status, :notes,
                     :credit_override, :credit_terms,
                     { sale_order_items_attributes: [%i[
                       id product_id item_condition quantity unit_cost unit_discount
                       unit_final_price total_line_cost total_line_volume
                       total_line_weight _destroy
                     ]] }]
      )
    end

    def load_counts
      @load_counts ||= SaleOrder.group(:status).count
    end

    # --- Index helpers (extracted for readability) ---

    def build_base_scope
      items_sql   = '(SELECT COALESCE(SUM(quantity),0) FROM sale_order_items soi WHERE soi.sale_order_id = sale_orders.id) AS items_count'
      paid_sql    = "(SELECT COALESCE(SUM(amount),0) FROM payments p WHERE p.sale_order_id = sale_orders.id AND p.status = 'Completed') AS total_paid_value"
      balance_sql = "#{SaleOrder::BALANCE_DUE_SQL} AS balance_due_value"

      SaleOrder.joins(:user).includes(:user)
               .select('sale_orders.*', items_sql, paid_sql, balance_sql)
    end

    def apply_sorting(scope)
      sort = params[:sort].presence
      dir  = params[:dir].to_s.downcase == 'asc' ? 'ASC' : 'DESC'
      sort_map = {
        'date' => 'sale_orders.order_date',
        'created' => 'sale_orders.created_at',
        'customer' => 'users.name',
        'total_mxn' => 'sale_orders.total_order_value',
        'items' => 'items_count',
        'paid' => 'total_paid_value',
        'balance' => 'balance_due_value'
      }

      if sort_map.key?(sort)
        scope.order(Arel.sql("#{sort_map[sort]} #{dir}"))
      else
        scope.order(created_at: :desc)
      end
    end

    def apply_filters(scope)
      scope = scope.where(status: @status_filter) if @status_filter.present? && @status_filter != 'all'

      scope = scope.where(Arel.sql("#{SaleOrder::BALANCE_DUE_SQL} > 0")) if @due_filter

      scope = apply_search(scope) if @q.present?
      scope
    end

    def apply_search(scope)
      adapter  = ActiveRecord::Base.connection.adapter_name.downcase
      postgres = adapter.include?('postgres')
      id_cast  = postgres ? 'sale_orders.id::text' : 'CAST(sale_orders.id AS TEXT)'
      name_cond = postgres ? 'users.name ILIKE ?' : 'LOWER(users.name) LIKE ?'
      term = postgres ? "%#{@q}%" : "%#{@q.downcase}%"

      if (m = @q.match(/\A#?(\d+)\z/))
        scope.where(["sale_orders.id = ? OR #{name_cond}", m[1].to_i, term])
      else
        scope.where(["#{id_cast} LIKE ? OR #{name_cond}", term, term])
      end
    end

    def build_status_counts(_filtered_scope)
      statuses = %w[Pending Confirmed Preparing Shipped Delivered Canceled]

      # Global counts (unaffected by filters)
      global_grouped = SaleOrder.group(:status).count
      @counts_global = statuses.index_with { |s| global_grouped[s] || 0 }

      # Filtered counts (respecting search + status + due filters)
      counts_scope = SaleOrder.joins(:user)
      counts_scope = apply_search(counts_scope) if @q.present?
      counts_scope = counts_scope.where(status: @status_filter) if @status_filter.present? && @status_filter != 'all'
      filtered_grouped = counts_scope.group(:status).count
      @counts = statuses.index_with { |s| filtered_grouped[s] || 0 }
    end

    def csv_for_sale_orders(relation)
      require 'csv'
      CSV.generate(headers: true) do |csv|
        csv << ['ID', 'Customer', 'Order Date', 'Status', 'Items', 'Total', 'Pagado', 'Adeudo', 'Discount']
        relation.each do |so|
          csv << [
            so.id, so.user&.name, so.order_date, so.status,
            so.attributes['items_count'].to_i, so.total_order_value,
            so.attributes['total_paid_value'].to_d,
            so.attributes['balance_due_value'].to_d, so.discount
          ]
        end
      end
    end
  end
end
