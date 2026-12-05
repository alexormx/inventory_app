# frozen_string_literal: true

module Admin
  class ProductsController < ApplicationController
    include CustomAttributesParam
    before_action :authenticate_user!
    before_action :authorize_admin!
    before_action :set_product, only: %i[show edit update destroy purge_image activate deactivate resume assign_preorders
                                         discontinue reverse_discontinue link_catalog set_primary_image locations]
    before_action :set_active_tab, only: %i[new edit create update]
    before_action :fix_custom_attributes_param, only: %i[create update]
    before_action :load_counts, only: %i[index drafts active inactive]

    # Tamaño de página para listados en este controlador (cambiar aquí para afectar todas las vistas)
    PER_PAGE = 9

    # Mensaje único cuando se intenta publicar un producto sin stock publicable.
    # Publicar deja al cliente comprando algo que no podemos surtir, así que el
    # admin debe habilitar preventa/backorder o esperar a que entre stock.
    PUBLISH_GUARD_MESSAGE = 'No tiene stock publicable (piezas libres con ubicación o en tránsito). ' \
                            'Habilita preventa o backorder, o espera a que entre stock, antes de publicar.'

    def index
      @q = params[:q].to_s.strip
      current_status = params[:status].presence || 'all'
      current_location = params[:location].presence || 'all'
      with_stock_only = ActiveModel::Type::Boolean.new.cast(params[:with_stock])
      in_transit_only = ActiveModel::Type::Boolean.new.cast(params[:in_transit])
      scope = Product.all
      scope = apply_status_filter(scope, current_status)
      scope = apply_location_filter(scope, current_location)
      scope = scope.publishable if with_stock_only
      scope = scope.with_in_transit_stock if in_transit_only
      if @q.present?
        term = "%#{@q.downcase}%"
        scope = scope.where('LOWER(product_name) LIKE ? OR LOWER(product_sku) LIKE ?', term, term)
      end
      @sort = params[:sort].presence || 'recent'
      scope = apply_sort(scope, @sort)
      @products = scope.includes(product_images_attachments: :blob).page(params[:page]).per(PER_PAGE)

      # Pre-cargar conteos de inventario para evitar N+1 queries
      product_ids = @products.map(&:id)
      @inventory_counts = Inventory.where(product_id: product_ids)
                                   .group(:product_id, :status)
                                   .count

      @location_piece_counts = load_location_piece_counts(product_ids)

      compute_counts
    end

    def show; end

    # Desglose de ubicaciones físicas de las piezas de un modelo (para el modal
    # de la tarjeta de producto). Sólo cuenta piezas en estatus que requieren
    # ubicación (en bodega). Se carga de forma lazy dentro de un turbo-frame.
    def locations
      scope = @product.inventories.where(status: Inventory::STATUSES_REQUIRING_LOCATION)
      @unlocated_count = scope.where(inventory_location_id: nil).count
      grouped = scope.where.not(inventory_location_id: nil).group(:inventory_location_id).count
      locations_by_id = InventoryLocation.where(id: grouped.keys).index_by(&:id)
      # Ordenado por mayor cantidad de piezas; cada entrada: [InventoryLocation, qty]
      @location_rows = grouped.sort_by { |_id, qty| -qty }
                              .filter_map { |id, qty| [locations_by_id[id], qty] if locations_by_id[id] }
      @located_count = @location_rows.sum { |_loc, qty| qty }
      render layout: false
    end

    def new
      @product = Product.new
    end

    def edit; end

    def create
      @product = Product.new(product_params)
      if @product.save
        flash[:notice] = 'Product created successfully.'
        redirect_to admin_products_path
      else
        flash.now[:alert] = "Error creating product: #{@product.errors.full_messages.join(', ')}"
        render :new, status: :unprocessable_entity
      end
    end

    def update
      if @product.update(product_params.except(:product_images))
        params[:product][:product_images]&.each do |image|
          @product.product_images.attach(image)
        end

        flash[:notice] = 'Product updated successfully.'
        redirect_to admin_product_path(@product)
      else
        flash.now[:alert] = "Error updating product: #{@product.errors.full_messages.join(', ')}"
        render :edit, status: :unprocessable_entity
      end
    end

    def assign_preorders
      Preorders::PreorderAllocator.new(@product).call
      redirect_to admin_product_path(@product), notice: 'Preórdenes asignadas (si había disponibilidad).'
    end

    def destroy
      if @product.destroy
        flash[:notice] = 'Product deleted successfully.'
        redirect_to admin_products_path
      else
        flash[:alert] = 'Error deleting product.'
        redirect_to admin_product_path(@product)
      end
    end

    def purge_image
      image = @product.product_images.find(params[:image_id])
      image_id = image.id
      was_primary = @product.primary_product_image_attachment_id == image.id
      image.purge # or purge_later for async
      @product.update_column(:primary_product_image_attachment_id, nil) if was_primary
      @product.reload.clear_primary_product_image_if_missing!

      respond_to do |format|
        format.html { redirect_to edit_admin_product_path(@product, tab: 'media'), notice: 'Image removed successfully.' }
        format.turbo_stream { render turbo_stream: turbo_stream.remove("image_#{image_id}") } # optional: for dynamic deletion
      end
    end

    def set_primary_image
      @product.set_primary_product_image!(params[:image_id])
      redirect_to edit_admin_product_path(@product, tab: 'media'), notice: 'Imagen principal actualizada.'
    rescue ActiveRecord::RecordNotFound
      redirect_to edit_admin_product_path(@product, tab: 'media'), alert: 'Imagen no encontrada para este producto.'
    end

    def catalog_status
      @q = params[:q].to_s.strip
      @link_filter = params[:linked].to_s.strip
      @barcode_filter = params[:barcode_match].to_s.strip
      @supplier_code_filter = params[:supplier_code_match].to_s.strip
      @sort = params[:sort].presence || "name_asc"

      scope = Product.includes(:supplier_catalog_item).all

      if @q.present?
        term = "%#{@q.downcase}%"
        scope = scope.where("LOWER(product_name) LIKE ? OR LOWER(product_sku) LIKE ?", term, term)
      end

      case @link_filter
      when "yes"
        scope = scope.joins(:supplier_catalog_item)
      when "no"
        scope = scope.left_joins(:supplier_catalog_item).where(supplier_catalog_items: { id: nil })
      end

      # Supplier code match filter (only applies to linked products)
      case @supplier_code_filter
      when "match"
        scope = scope.joins(:supplier_catalog_item)
          .where("products.supplier_product_code IS NOT NULL AND products.supplier_product_code != '' AND products.supplier_product_code = supplier_catalog_items.supplier_product_code")
      when "mismatch"
        scope = scope.joins(:supplier_catalog_item)
          .where("products.supplier_product_code IS NOT NULL AND products.supplier_product_code != '' AND supplier_catalog_items.supplier_product_code IS NOT NULL AND supplier_catalog_items.supplier_product_code != '' AND products.supplier_product_code != supplier_catalog_items.supplier_product_code")
      when "no_code"
        scope = scope.joins(:supplier_catalog_item)
          .where("products.supplier_product_code IS NULL OR products.supplier_product_code = '' OR supplier_catalog_items.supplier_product_code IS NULL OR supplier_catalog_items.supplier_product_code = ''")
      end

      # Barcode match filter (only applies to linked products)
      case @barcode_filter
      when "match"
        scope = scope.joins(:supplier_catalog_item)
          .where("products.barcode IS NOT NULL AND products.barcode != '' AND products.barcode = supplier_catalog_items.barcode")
      when "mismatch"
        scope = scope.joins(:supplier_catalog_item)
          .where("products.barcode IS NOT NULL AND products.barcode != '' AND supplier_catalog_items.barcode IS NOT NULL AND supplier_catalog_items.barcode != '' AND products.barcode != supplier_catalog_items.barcode")
      when "no_barcode"
        scope = scope.joins(:supplier_catalog_item)
          .where("products.barcode IS NULL OR products.barcode = '' OR supplier_catalog_items.barcode IS NULL OR supplier_catalog_items.barcode = ''")
      end

      scope = case @sort
              when "name_asc" then scope.order(product_name: :asc)
              when "name_desc" then scope.order(product_name: :desc)
              when "sku" then scope.order(product_sku: :asc)
              when "recent" then scope.order(created_at: :desc)
              else scope.order(product_name: :asc)
              end

      @products = scope.page(params[:page]).per(25)

      @total = Product.count
      @linked = Product.joins(:supplier_catalog_item).count
      @unlinked = @total - @linked

      # Barcode match counters (among linked products)
      @barcode_match = Product.joins(:supplier_catalog_item)
        .where("products.barcode IS NOT NULL AND products.barcode != '' AND products.barcode = supplier_catalog_items.barcode").count
      @barcode_mismatch = Product.joins(:supplier_catalog_item)
        .where("products.barcode IS NOT NULL AND products.barcode != '' AND supplier_catalog_items.barcode IS NOT NULL AND supplier_catalog_items.barcode != '' AND products.barcode != supplier_catalog_items.barcode").count
      @barcode_missing = @linked - @barcode_match - @barcode_mismatch

      # Supplier code match counters (among linked products)
      @supplier_code_match = Product.joins(:supplier_catalog_item)
        .where("products.supplier_product_code IS NOT NULL AND products.supplier_product_code != '' AND products.supplier_product_code = supplier_catalog_items.supplier_product_code").count
      @supplier_code_mismatch = Product.joins(:supplier_catalog_item)
        .where("products.supplier_product_code IS NOT NULL AND products.supplier_product_code != '' AND supplier_catalog_items.supplier_product_code IS NOT NULL AND supplier_catalog_items.supplier_product_code != '' AND products.supplier_product_code != supplier_catalog_items.supplier_product_code").count
      @supplier_code_missing = @linked - @supplier_code_match - @supplier_code_mismatch
    end

    def link_catalog
      catalog_item = SupplierCatalogItem.find(params[:catalog_item_id])
      catalog_item.update!(product: @product)
      redirect_to catalog_status_admin_products_path(linked: params[:return_filter], q: params[:return_q], sort: params[:return_sort], page: params[:return_page]),
                  notice: "\"#{@product.product_name}\" vinculado a catálogo \"#{catalog_item.canonical_name}\"."
    rescue ActiveRecord::RecordNotFound
      redirect_to catalog_status_admin_products_path, alert: "Artículo de catálogo no encontrado."
    rescue StandardError => e
      redirect_to catalog_status_admin_products_path, alert: "Error al vincular: #{e.message}"
    end

    def search
      q = params[:query].to_s.strip
      return render json: [] if q.blank? || q.length < 3

      pattern = "%#{ActiveRecord::Base.sanitize_sql_like(q)}%"

      products = Product
                 .includes(product_images_attachments: :blob) # avoids N+1 when calling variant
                 .where(
                   'LOWER(product_name) LIKE LOWER(?) OR LOWER(product_sku) LIKE LOWER(?) OR LOWER(whatsapp_code) LIKE LOWER(?)',
                   pattern, pattern, pattern
                 )
                 .order(:product_name)
                 .limit(20)

      # Pre-fetch inventory counts to avoid N+1
      product_ids = products.map(&:id)
      inventory_counts = Inventory.where(product_id: product_ids)
                                  .group(:product_id, :status)
                                  .count
      free_by_condition = free_stock_by_condition(product_ids)

      render json: products.map { |product|
        thumb_url = if product.product_images.attached?
                      begin
                        url_for(product.primary_product_image.variant(resize_to_limit: [40, 40]).processed)
                      rescue StandardError => e
                        Rails.logger.warn("[Admin::ProductsController#search] Variant error for product=#{product.id}: #{e.class} #{e.message}")
                        helpers.asset_path('placeholder.png')
                      end
                    else
                      helpers.asset_path('placeholder.png')
                    end

        # Calculate inventory stats for this product
        available = inventory_counts[[product.id, 'available']].to_i
        reserved = inventory_counts[[product.id, 'reserved']].to_i
        in_transit = inventory_counts[[product.id, 'in_transit']].to_i
        pre_reserved = inventory_counts[[product.id, 'pre_reserved']].to_i

        {
          id: product.id,
          product_name: product.product_name,
          product_sku: product.product_sku,
          whatsapp_code: product.whatsapp_code,
          selling_price: product.selling_price.to_f,
          weight_gr: product.weight_gr,
          length_cm: product.length_cm,
          width_cm: product.width_cm,
          height_cm: product.height_cm,
          unit_volume_cm3: product.unit_volume_cm3.to_f,
          unit_weight_gr: product.unit_weight_gr.to_f,
          thumbnail_url: thumb_url,
          # Inventory info
          stock_available: available,
          stock_reserved: reserved,
          stock_in_transit: in_transit,
          stock_pre_reserved: pre_reserved,
          stock_sellable: available + in_transit, # What can potentially be sold
          # Piezas libres por condición y la condición sugerida para una línea
          # nueva: una pieza "suelta" nunca cubre una línea "Nuevo".
          stock_by_condition: free_by_condition[product.id] || {},
          default_condition: default_condition_for(free_by_condition[product.id])
        }
      }
    end

    def activate
      unless publish_if_eligible(@product)
        respond_to do |format|
          format.turbo_stream { redirect_to admin_products_path(status: params[:source_tab]), alert: PUBLISH_GUARD_MESSAGE }
          format.html { redirect_to admin_products_path(status: params[:source_tab]), alert: PUBLISH_GUARD_MESSAGE }
        end
        return
      end
      @source_tab = params[:source_tab].presence || 'all'
      # Recompute counts AFTER status change
      load_counts
      prepare_source_tab_collection(@source_tab)
      # Provide collection expected by turbo stream partial
      @products = @source_products
      respond_to do |format|
        format.turbo_stream
        format.html { redirect_to admin_products_path(status: params[:source_tab]), notice: 'Product activated' }
      end
    end

    def deactivate
      # Desactivación manual: limpiamos auto_paused para que no aparezca en la
      # cola de revisión (fue decisión del admin, no del sistema).
      @product.update(status: 'inactive', auto_paused: false)
      @source_tab = params[:source_tab].presence || 'all'
      load_counts
      prepare_source_tab_collection(@source_tab)
      @products = @source_products
      respond_to do |format|
        format.turbo_stream
        format.html { redirect_to admin_products_path(status: params[:source_tab]), notice: 'Product deactivated' }
      end
    end

    # Cola de revisión: productos que el sistema pausó automáticamente (sin stock
    # publicable). El admin los revisa uno a uno y aprueba la despausada. Se
    # muestra una señal de stock por producto para distinguir los que YA tienen
    # stock (listos para despausar) de los que siguen sin stock.
    def pause_queue
      @q = params[:q].to_s.strip
      @filter = params[:filter].presence
      scope = Product.auto_paused_queue.includes(:product_images_attachments)
      if @q.present?
        term = "%#{@q.downcase}%"
        scope = scope.where('LOWER(product_name) LIKE ? OR LOWER(product_sku) LIKE ?', term, term)
      end
      scope = scope.eligible_for_publication if @filter == 'eligible'
      @eligible_count = Product.auto_paused_queue.eligible_for_publication.count
      @products = scope.order(auto_paused_at: :desc).page(params[:page]).per(PER_PAGE)

      # Si la página actual quedó fuera de rango (p.ej. al republicar el último
      # item de la página), redirige a la última válida en vez de mostrar vacío.
      if @products.out_of_range? && @products.total_pages.positive?
        redirect_to pause_queue_admin_products_path(page: @products.total_pages, q: @q.presence, filter: @filter)
        return
      end

      product_ids = @products.map(&:id)
      @publishable_counts = load_publishable_piece_counts(product_ids)
    end

    # Aprueba la despausada de un producto de la cola. Guardado por la misma
    # verificación que activate: si no tiene stock publicable, se bloquea y se
    # le pide al admin habilitar preventa/backorder.
    def resume
      return_params = params.permit(:page, :q, :filter).to_h.compact_blank
      if publish_if_eligible(@product)
        redirect_to pause_queue_admin_products_path(return_params), notice: "\"#{@product.product_name}\" republicado."
      else
        redirect_to pause_queue_admin_products_path(return_params), alert: PUBLISH_GUARD_MESSAGE
      end
    end

    # Mark product as discontinued and convert all "new" inventory to "misb" with new price
    def discontinue
      price = params[:price].to_d
      return render json: { error: 'El precio debe ser mayor a 0' }, status: :unprocessable_entity if price <= 0

      service = Products::DiscontinueService.new(@product)
      result = service.discontinue!(misb_price: price)

      render json: {
        status: 'ok',
        message: "Producto descontinuado. #{result[:converted_count]} piezas convertidas a MISB.",
        converted_count: result[:converted_count]
      }
    rescue StandardError => e
      render json: { error: e.message }, status: :unprocessable_entity
    end

    # Reverse discontinuation: convert all "misb" inventory back to "new"
    def reverse_discontinue
      new_price = params[:price].present? ? params[:price].to_d : nil

      service = Products::DiscontinueService.new(@product)
      result = service.reverse!(new_price: new_price)

      render json: {
        status: 'ok',
        message: "Producto restaurado a producción. #{result[:converted_count]} piezas convertidas a Nuevo.",
        converted_count: result[:converted_count]
      }
    rescue StandardError => e
      render json: { error: e.message }, status: :unprocessable_entity
    end

    # --- Vistas por estado ---
    #
    # Las tres se pintan dentro de turbo-frame#products_frame al navegar entre
    # pestañas, y ahí el layout sobra. Pero al entrar por URL directa la
    # respuesta salía sin <head>: sin JS, Turbo no arrancaba y los botones
    # Activar/Inactivar (data-turbo-method: :patch) se degradaban a GET contra
    # rutas que sólo aceptan PATCH. Servir el layout cuando NO es petición de
    # frame deja funcionando ambos caminos sin abrir una ruta GET que mute.
    def drafts
      @q = params[:q].to_s.strip
      scope = Product.where(status: 'draft').includes(:product_images_attachments)
      if @q.present?
        term = "%#{@q.downcase}%"
        scope = scope.where('LOWER(product_name) LIKE ? OR LOWER(product_sku) LIKE ?', term, term)
      end
      @sort = params[:sort].presence
      scope = apply_sort(scope, @sort)
      @products = scope.page(params[:page]).per(PER_PAGE)
      compute_counts
      render :drafts, layout: !turbo_frame_request?
    end

    def active
      @q = params[:q].to_s.strip
      scope = Product.where(status: 'active').includes(:product_images_attachments)
      if @q.present?
        term = "%#{@q.downcase}%"
        scope = scope.where('LOWER(product_name) LIKE ? OR LOWER(product_sku) LIKE ?', term, term)
      end
      @sort = params[:sort].presence
      scope = apply_sort(scope, @sort)
      @products = scope.page(params[:page]).per(PER_PAGE)
      compute_counts
      render :active, layout: !turbo_frame_request?
    end

    def inactive
      @q = params[:q].to_s.strip
      scope = Product.where(status: 'inactive').includes(:product_images_attachments)
      if @q.present?
        term = "%#{@q.downcase}%"
        scope = scope.where('LOWER(product_name) LIKE ? OR LOWER(product_sku) LIKE ?', term, term)
      end
      @sort = params[:sort].presence
      scope = apply_sort(scope, @sort)
      @products = scope.page(params[:page]).per(PER_PAGE)
      compute_counts
      render :inactive, layout: !turbo_frame_request?
    end

    private

    # { product_id => { 'loose' => 1, ... } } con piezas libres (recibidas o en
    # camino, sin apartar en carritos) por condición.
    def free_stock_by_condition(product_ids)
      Inventories::Availability.claimable(Inventory.committable)
                               .where(product_id: product_ids)
                               .group(:product_id, :item_condition)
                               .count
                               .each_with_object({}) do |((pid, cond), count), acc|
        key = Inventories::Availability.normalize_condition(cond)
        (acc[pid] ||= Hash.new(0))[key] += count
      end
    end

    # Nuevo si hay piezas nuevas; si no, la condición con más piezas libres.
    def default_condition_for(counts)
      counts = counts.to_h
      return 'brand_new' if counts.empty? || counts['brand_new'].to_i.positive?

      counts.max_by { |_cond, count| count }.first
    end

    # Publica el producto sólo si es elegible (tiene stock publicable o permite
    # preventa/backorder). Devuelve true si lo publicó, false si lo bloqueó.
    # Limpia auto_paused porque ya pasó la revisión del admin.
    def publish_if_eligible(product)
      product.publish_if_eligible!
    end

    # Cuenta las piezas publicables (libres con ubicación o en tránsito) por
    # producto, en una sola consulta, para mostrar la señal de stock en la cola.
    # => { product_id => Int }
    def load_publishable_piece_counts(product_ids)
      return {} if product_ids.blank?

      avail = Inventory.statuses[:available]
      transit = Inventory.statuses[:in_transit]
      Inventory.where(product_id: product_ids, sale_order_id: nil)
               .where(
                 '(status = :avail AND inventory_location_id IS NOT NULL) OR status = :transit',
                 avail: avail, transit: transit
               )
               .group(:product_id)
               .count
    end

    def load_counts
      compute_counts
    end

    def set_active_tab
      @active_tab = params[:active_tab].presence || params[:tab].presence || 'basic'
    end

    def compute_counts
      q = params[:q].to_s.strip
      base = Product.all
      if q.present?
        term = "%#{q.downcase}%"
        base = base.where('LOWER(product_name) LIKE ? OR LOWER(product_sku) LIKE ?', term, term)
      end
      # Aplicar también el filtro de status actual para los contadores inferiores
      current_status = params[:status].presence || 'all'
      filtered_base = apply_status_filter(base, current_status)
      # Globales (no dependen de q)
      @counts_global = {
        draft: Product.where(status: 'draft').count,
        active: Product.where(status: 'active').count,
        inactive: Product.where(status: 'inactive').count
      }
      # Pendientes en la cola de revisión (pausados por el sistema)
      @auto_paused_count = Product.auto_paused_queue.count
      # Inferiores (dependen de q)
      @counts = {
        draft: filtered_base.where(status: 'draft').count,
        active: filtered_base.where(status: 'active').count,
        inactive: filtered_base.where(status: 'inactive').count
      }
      # Conteos de ubicación (dependen de q + status actual) y atajos rápidos
      @location_counts = {
        missing: filtered_base.missing_location.count,
        present: filtered_base.with_confirmed_location.count
      }
      base_for_shortcuts = base
      @shortcut_counts = {
        active_missing: apply_status_filter(base_for_shortcuts, 'active').missing_location.count,
        draft_or_inactive_present: apply_status_filter(base_for_shortcuts, 'draft_or_inactive').with_confirmed_location.count,
        draft_or_inactive_present_stock: apply_status_filter(base_for_shortcuts, 'draft_or_inactive').publishable.count,
        in_transit: base_for_shortcuts.with_in_transit_stock.count
      }
    end

    def order_by_available_stock(scope, direction)
      dir = direction.to_s.downcase == 'asc' ? 'ASC' : 'DESC'
      available_status = Inventory.statuses[:available].to_i
      count_sql = "(SELECT COUNT(*) FROM inventories WHERE inventories.product_id = products.id AND inventories.status = #{available_status})"
      scope.select("products.*, #{count_sql} AS available_stock_count")
           .order(Arel.sql("#{count_sql} #{dir}, products.id #{dir}"))
    end

    # Ordena por cantidad de piezas en bodega que YA tienen ubicación física
    # confirmada (status que requieren ubicación + inventory_location_id no nulo).
    def order_by_located_stock(scope, direction)
      dir = direction.to_s.downcase == 'asc' ? 'ASC' : 'DESC'
      status_ids = Inventory::STATUSES_REQUIRING_LOCATION.map { |s| Inventory.statuses[s].to_i }
      count_sql = ActiveRecord::Base.sanitize_sql_array([
                                                          '(SELECT COUNT(*) FROM inventories WHERE inventories.product_id = products.id ' \
                                                          'AND inventories.status IN (?) AND inventories.inventory_location_id IS NOT NULL)',
                                                          status_ids
                                                        ])
      scope.select("products.*, #{count_sql} AS located_stock_count")
           .order(Arel.sql("#{count_sql} #{dir}, products.id #{dir}"))
    end

    # Ordena por VALOR del stock publicable: suma del purchase_cost de las piezas
    # :available, libres (sin sale_order) y con ubicación física confirmada. Es el
    # valor en inventario de lo que el producto puede vender de inmediato; alimenta
    # el orden por defecto del atajo "Listos para publicar".
    def order_by_publishable_value(scope, direction)
      dir = direction.to_s.downcase == 'asc' ? 'ASC' : 'DESC'
      available_status = Inventory.statuses[:available].to_i
      value_sql = '(SELECT COALESCE(SUM(inventories.purchase_cost), 0) FROM inventories ' \
                  'WHERE inventories.product_id = products.id ' \
                  "AND inventories.status = #{available_status} " \
                  'AND inventories.inventory_location_id IS NOT NULL ' \
                  'AND inventories.sale_order_id IS NULL)'
      scope.select("products.*, #{value_sql} AS publishable_value")
           .order(Arel.sql("#{value_sql} #{dir}, products.id #{dir}"))
    end

    # Conteo de piezas con/sin ubicación por producto, en una sola consulta.
    # Sólo considera estatus que requieren ubicación (piezas físicas en bodega).
    # => { product_id => { located: Int, unlocated: Int } }
    def load_location_piece_counts(product_ids)
      return {} if product_ids.blank?

      rows = Inventory.where(product_id: product_ids, status: Inventory::STATUSES_REQUIRING_LOCATION)
                      .group(:product_id)
                      .pluck(
                        :product_id,
                        Arel.sql('COUNT(*) FILTER (WHERE inventory_location_id IS NOT NULL)'),
                        Arel.sql('COUNT(*) FILTER (WHERE inventory_location_id IS NULL)')
                      )
      rows.each_with_object({}) do |(pid, located, unlocated), acc|
        acc[pid] = { located: located.to_i, unlocated: unlocated.to_i }
      end
    end

    def apply_status_filter(scope, current_status)
      case current_status
      when 'all', nil, ''
        scope
      when 'draft_or_inactive'
        scope.where(status: %w[draft inactive])
      else
        scope.where(status: current_status)
      end
    end

    def apply_location_filter(scope, current_location)
      case current_location
      when 'missing'  then scope.missing_location
      when 'present'  then scope.with_confirmed_location
      else scope
      end
    end

    def fix_custom_attributes_param
      return if params[:product].blank?

      coerce_custom_attributes!(params[:product]) # <- del concern
    end

    def prepare_source_tab_collection(tab)
      scope = Product.all
      scope = case tab
              when 'draft' then scope.where(status: 'draft')
              when 'active' then scope.where(status: 'active')
              when 'inactive' then scope.where(status: 'inactive')
              else scope # 'all'
              end
      # sort param reuse minimal (recent vs name vs others handled by apply_sort)
      @sort = params[:sort].presence
      scope = apply_sort(scope, @sort) if respond_to?(:apply_sort)
      @source_products = scope.page(params[:page]).per(PER_PAGE)
    end

    # Strong parameters for product
    def product_params
      params.expect(
        product: [:product_sku,
                  :whatsapp_code,
                  :barcode,
                  :supplier_product_code,
                  :series,
                  :brand,
                  :category,
                  :description,
                  :product_name,
                  :reorder_point,
                  :selling_price,
                  :maximum_discount,
                  :minimum_price,
                  :discount_limited_stock,
                  :backorder_allowed,
                  :preorder_available,
                  :status,
                  :primary_product_image_attachment_id,
                  :product_images,
                  :weight_gr,
                  :length_cm,
                  :width_cm,
                  :height_cm,
                  :launch_date,
                  :package_type,
                  :scale,
                  :show_scale_publicly,
                  { custom_attributes: {}, # allow custom attributes as a hash
                    product_images: [] }] # allow multiple file uploads
      )
    end

    def set_product
      id = params[:id] || params[:product_id]
      begin
        @product = Product.friendly.find(id)
      rescue ActiveRecord::RecordNotFound
        respond_to do |format|
          format.html { redirect_to admin_products_path, alert: 'Product not found.' }
          format.json { render json: { error: 'Product not found' }, status: :not_found }
        end
      end
    end

    def apply_sort(scope, sort_param)
      case sort_param
      when 'name_asc'        then scope.order(Arel.sql('LOWER(product_name) ASC'))
      when 'name_desc'       then scope.order(Arel.sql('LOWER(product_name) DESC'))
      when 'name'            then scope.order(Arel.sql('LOWER(product_name) ASC'))
      when 'sku'             then scope.order(Arel.sql('LOWER(product_sku) ASC'))
      when 'price_asc'       then scope.order(selling_price: :asc)
      when 'price_desc'      then scope.order(selling_price: :desc)
      when 'stock_asc'       then order_by_available_stock(scope, :asc)
      when 'stock_desc'      then order_by_available_stock(scope, :desc)
      when 'located_asc'     then order_by_located_stock(scope, :asc)
      when 'located_desc'    then order_by_located_stock(scope, :desc)
      when 'purchase_qty'    then scope.order(total_purchase_quantity: :desc)
      when 'purchase_value'  then scope.order(total_purchase_value: :desc)
      when 'sales_value'     then scope.order(total_sales_value: :desc)
      when 'inventory_value' then scope.order(current_inventory_value: :desc)
      when 'publishable_value' then order_by_publishable_value(scope, :desc)
      when 'profit'          then scope.order(current_profit: :desc)
      when 'recent'          then scope.order(created_at: :desc)
      when 'oldest'          then scope.order(created_at: :asc)
      else
        scope.order(created_at: :desc)
      end
    end
  end
end
