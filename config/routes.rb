# frozen_string_literal: true

Rails.application.routes.draw do
  get 'pages/privacy_notice', to: redirect('/aviso-de-privacidad', status: 301)
  get 'carts/show', to: redirect('/cart', status: 301)
  get 'products/index', to: redirect('/catalog', status: 301)
  get 'products/show', to: redirect('/catalog', status: 301)
  post '/accept_cookies', to: 'users#accept_cookies', as: :accept_cookies

  # Newsletter subscription
  resources :newsletter_subscribers, only: [:create]

  # User profile
  resource :profile, only: %i[show edit update]

  # Devise authentication for all users
  devise_for :users, controllers: { registrations: 'users/registrations' }

  # La referencia de la API vive en el admin; marcadores viejos de /api-docs
  get '/api-docs(/*rest)', to: redirect('/admin/api_guide/reference')

  # Admin namespace
  namespace :admin do
    get 'order_alerts', to: 'order_alerts#index', as: :order_alerts
    resources :shopping_carts, only: %i[index show]
    # Quick Add Collectible (producto usado + inventario en un paso)
    get 'collectibles/quick_add', to: 'collectibles#quick_add', as: :collectibles_quick_add
    post 'collectibles/quick_add', to: 'collectibles#create_quick_add'
    get 'collectibles/search_products', to: 'collectibles#search_products', as: :collectibles_search_products
    post 'collectibles/ai_lookups', to: 'collectible_ai_lookups#create', as: :collectible_ai_lookups
    get 'collectibles/ai_lookups/:id', to: 'collectible_ai_lookups#show', as: :collectible_ai_lookup
    # Guías de la búsqueda con IA (sitios y tipos de cambio)
    resources :collectible_lookup_sources, path: 'collectibles/lookup_sources', except: [:show] do
      collection do
        post :install_defaults
        patch :rates
      end
    end

    # Collectibles index/edit (cada inventario coleccionable es una pieza única)
    resources :collectibles, only: %i[index edit update] do
      member do
        delete 'images/:image_id', to: 'collectibles#purge_image', as: :purge_image
      end
    end

    # Sales Orders Audit
    get 'sale_orders_audit', to: 'sale_orders_audits#index', as: :sale_orders_audit
    post 'sale_orders_audit/fix', to: 'sale_orders_audits#fix_gaps', as: :sale_orders_audit_fix
    # Fallback (si alguien hace GET por error, redirigir al índice)
    get  'sale_orders_audit/fix', to: redirect('/admin/sale_orders_audit')
    # Inventory Audit
    get 'inventory_audit', to: 'inventory_audits#index', as: :inventory_audit
    post 'inventory_audit/fix', to: 'inventory_audits#fix_inconsistencies', as: :inventory_audit_fix
    post 'inventory_audit/fix_missing_so_lines', to: 'inventory_audits#fix_missing_so_lines',
                                                 as: :inventory_audit_fix_missing_so_lines
    post 'inventory_audit/auto_assign', to: 'inventory_audits#auto_assign', as: :inventory_audit_auto_assign
    # Inventory Events (audit trail de cambios de costo / desvinculaciones)
    resources :inventory_events, only: [:index]
    # Physical inventory verification (one exact Inventory row per write)
    # bulk_review/bulk conservan esa garantía: reciben IDs exactos y llaman al
    # servicio una vez por unidad. No existe asignación por producto+cantidad.
    resources :inventory_verifications, only: %i[index show create] do
      collection do
        post :bulk_review
        post :bulk
      end
    end
    # Inventory reconciliation trigger
    resources :inventory_reconciliations, only: [:create]
    # Preorders audit
    get  'preorders_audit', to: 'preorders_audits#index', as: :preorders_audit
    post 'preorders_audit/fix', to: 'preorders_audits#fix', as: :preorders_audits_fix
    resources :visitor_logs, only: [:index]
    resources :reviews, only: %i[index destroy] do
      member do
        patch :approve
        patch :reject
      end
    end
    resources :comments, only: %i[index destroy] do
      member do
        patch :approve
        patch :reject
      end
    end
    resources :posts do
      member do
        patch :publish
        patch :unpublish
      end
    end

    # Inventory Management views
    get 'inventory', to: 'inventory#index', as: :inventory
    get 'inventory/location_explorer', to: 'inventory#location_explorer', as: :inventory_location_explorer
    get 'inventory/unlocated', to: 'inventory#unlocated', as: :inventory_unlocated
    get 'inventory/unlocated_items/:product_id', to: 'inventory#unlocated_items', as: :inventory_unlocated_items
    post 'inventory/bulk_assign_location', to: 'inventory#bulk_assign_location', as: :inventory_bulk_assign_location

    # Lote de ubicación: se elige el estante una vez y se le van agregando
    # productos antes de confirmar todo junto.
    scope path: 'inventory/location_batch', controller: 'location_assignment_batches',
          as: :location_assignment_batch do
      post   'location',            action: :set_location, as: :location
      post   'lines',               action: :add_line,     as: :lines
      post   'lines/:product_id/all', action: :add_all,    as: :add_all_lines
      post   'assign',              action: :assign_all,   as: :assign_all
      patch  'lines/:product_id',   action: :update_line,  as: :line
      delete 'lines/:product_id',   action: :remove_line,  as: :remove_line
      delete 'clear',               action: :clear,        as: :clear
      get    'review',              action: :review,       as: :review
      post   'confirm',             action: :confirm,      as: :confirm
    end
    get 'inventory/location_contents/:location_id', to: 'inventory#location_contents', as: :inventory_location_contents
    get 'inventory/transfer', to: 'inventory#transfer', as: :inventory_transfer
    get 'inventory/location_items/:location_id', to: 'inventory#location_items', as: :inventory_location_items
    post 'inventory/execute_transfer', to: 'inventory#execute_transfer', as: :inventory_execute_transfer
    resources :inventory do
      member do
        get :items
        get :edit_status
        patch :update_status
        get :cancel_edit_status
        get :edit_location
        patch :update_location
        get :cancel_edit_location
      end
    end

    # Admin Dashboard
    get 'dashboard', to: 'dashboard#index', as: :dashboard
    get 'finances', to: 'finances#index', as: :finances
    get 'dashboard/profitable', to: 'dashboard#profitable', as: :dashboard_profitable
    get 'dashboard/inventory_top', to: 'dashboard#inventory_top', as: :dashboard_inventory_top
    get 'dashboard/categories_rank', to: 'dashboard#categories_rank', as: :dashboard_categories_rank
    get 'dashboard/customers_rank', to: 'dashboard#customers_rank', as: :dashboard_customers_rank
    # Geo stats for dashboard (JSON)
    get 'dashboard/geo', to: 'dashboard#geo', as: :dashboard_geo
    # Tablas/frames del dashboard (Turbo)
    get 'dashboard/sellers', to: 'dashboard#sellers', as: :dashboard_sellers

    # Inventory Locations (Warehouse Management)
    resources :inventory_locations do
      member do
        get :children
      end
      collection do
        get :tree
        get :options
        get :search
      end
    end

    # Location Types (configurable types for inventory locations)
    resources :location_types, except: [:show] do
      member do
        patch :move
      end
    end

    # Catalog Review (one-by-one product review workflow)
    resource :catalog_review, only: [] do
      get '/', action: :show, as: ''
      post :link
      post :unlink
      post :sync_fields
      patch :update_name
      post :mark_reviewed
      post :unmark_reviewed
    end

    resource :supplier_catalog_review, only: [] do
      get '/', action: :show, as: ''
      post :mark_reviewed
      post :unmark_reviewed
    end

    # Catalog PDF generator (SOLO local: depende de Grover/Puppeteer)
    get  'catalog_pdf', to: 'catalog_pdf#show', as: :catalog_pdf
    get  'catalog_pdf/series', to: 'catalog_pdf#series', as: :catalog_pdf_series
    post 'catalog_pdf/generate', to: 'catalog_pdf#generate', as: :catalog_pdf_generate
    get  'catalog_pdf/progress', to: 'catalog_pdf#progress', as: :catalog_pdf_progress
    get  'catalog_pdf/download', to: 'catalog_pdf#download', as: :catalog_pdf_download

    # Product Management
    get 'products/drafts', to: 'products#drafts', as: :products_drafts
    get 'products/active', to: 'products#active', as: :products_active
    get 'products/inactive', to: 'products#inactive', as: :products_inactive

    resources :products do
      # Activar / Desactivar productos
      member do
        patch :activate
        patch :deactivate
        patch :resume
        post  :assign_preorders
        post  :discontinue
        post  :reverse_discontinue
        patch :set_primary_image
        get   :locations
      end
      # Image removal for ActiveStorage
      delete 'images/:image_id', to: 'products#purge_image', as: :purge_image

      # Product search as JSON
      collection do
        get 'search'
        get 'catalog_status'
        get 'pause_queue'
      end

      member do
        post :link_catalog
      end
    end

    # Product Enrichment (AI descriptions + attributes)
    resources :product_enrichment, only: [:index, :show] do
      member do
        get :status
        post :generate
        post :regenerate
        patch :update_draft
        post :publish
        post :reject
      end
      collection do
        get :queue
      end
    end

    # Category Attribute Templates
    resources :category_attribute_templates, except: [:show]

    resources :supplier_catalog_items, only: [:index, :show] do
      member do
        post :create_product
        post :link_product
        post :unlink_product
        post :clear_product_sku
        get  :review_sync
        post :apply_sync
        post :sync_product
        post :refresh_hlj
        post :refresh_takara_tomy_mall
        post :refresh_tomica_fandom
      end
      collection do
        get :discovery
        get :discovery_progress
        get :search
        post :preview_discovery
        post :run_discovery
        post :stop_discovery
        post :cancel_discovery
      end
    end

    # Deprecated standalone User Management (migrated to unified Users tabs)
    # resources :customers
    # resources :suppliers, only: [:index, :new, :create, :edit, :update]
    # resources :admins,   only: [:index, :new, :create, :edit, :update]

    # Purchase Orders
    resources :purchase_orders do
      patch :confirm_receipt, on: :member
      get :summary, on: :member
      collection do
        get :reception
        post :preview_reception
        post :commit_reception
        get :line_audit
        post :rebalance_all_mismatches
      end
      post :rebalance_inventory, on: :member
    end

    # Reports & Settings
    resources :reports, only: [:index] do
      collection do
        get :inventory_items
        get :inventory_items_with_locations
        get :cancellations
        get :stale_reservations
        post :cancel_reservation
      end
    end
    # Accounts Receivable simple report
    resources :receivables, only: [:index]

    # Shipping & Payment Methods Management
    resources :shipping_methods, except: [:show] do
      member do
        patch :toggle_active
      end
    end
    resources :payment_methods, except: [:show] do
      member do
        patch :toggle_active
      end
    end

    resources :settings, only: [:index] do
      collection do
        post :index # para guardar configuraciones simples (tax)
        post :sync_inventory_statuses
        post :backfill_sale_orders_totals
        post :backfill_inventory_sale_order_item_id
        get  :delivered_orders_debt_audit
        post :run_delivered_orders_debt_audit
        # Permitir GET directo (fallback) para evitar errores si el usuario refresca la URL POST
        get  :run_delivered_orders_debt_audit, to: redirect('/admin/settings/delivered_orders_debt_audit')
        post :reset_product_dimensions
        post :recalc_all_po_alpha_costs
        post :mark_distributed_costs
        post :reconcile_product_publication
      end
    end

    # System variables explorer
    resources :system_variables, only: %i[index create update]

    # Claves de API para integraciones (KataFrame)
    resources :api_keys, only: %i[index new create] do
      member { patch :revoke }
    end
    get 'api_guide', to: 'api_guide#show', as: :api_guide
    get 'api_guide/reference', to: 'api_guide#reference', as: :api_guide_reference
    get 'api_guide/openapi', to: 'api_guide#openapi', as: :api_guide_openapi, defaults: { format: :json }

    # General user management (admin-facing) con tabs
    resources :users, only: %i[index show new create edit update destroy] do
      collection do
        get :customers
        get :suppliers
        get :admins
        get :suggest
      end
      resources :shipping_addresses, controller: 'user_shipping_addresses' do
        member do
          patch :make_default
        end
      end
    end

    # Payments Management
    resources :payments, only: [:create]

    # Preventas y 'sobre pedido'
    get 'preorders', to: 'preorders#index', as: :preorders
    resources :favorites, only: %i[index show]
    # Cuentas del registro público sin confirmar su correo
    resources :unverified_accounts, only: :index do
      member do
        post :resend_confirmation
        post :confirm
      end
    end
    post 'preorders/assign_now', to: 'preorders#assign_now', as: :preorders_assign_now
    delete 'preorders/:id', to: 'preorders#destroy', as: :preorder
    post   'preorders/:id/cancel', to: 'preorders#cancel', as: :preorder_cancel

    # Sales Order Management
    resources :sale_orders do
      resources :sales_order_items, only: %i[create update destroy]
      resources :payments, only: %i[new create edit update destroy]
      resources :shipments, only: %i[new create edit update destroy]
      member do
        get :summary
        post :cancel
        get :prepare
        post :swap_piece
        post :ship
        post :deliver
        post :personal_deliver
        post :force_pending, to: 'sale_orders_status#force_pending'
        post :force_delivered, to: 'sale_orders_status#force_delivered'
        post :cancel_reservations, to: 'sale_orders#cancel_reservations'
        post :reassign, to: 'sale_orders#reassign'
        post :place_missing_in_receiving
      end
    end

    # Inventory Adjustments (Ledger)
    resources :inventory_adjustments do
      post :apply, on: :member
      post :reverse, on: :member
    end

    # Bitácora de correos enviados
    resources :email_logs, only: %i[index show]
    resources :newsletter_subscribers, only: %i[index destroy]
    resources :blocked_attempts, only: %i[index]

    # Pedidos por WhatsApp (carrito alternativo)
    resources :whatsapp_requests, only: %i[index show] do
      member do
        patch :mark_contacted
        patch :cancel
        get :convert
        post :convert_to_sale_order
      end
    end
  end
  # Public product views
  get '/catalog', to: 'products#index', as: :catalog
  # SEO-friendly brand and category landing pages
  get '/marca/:brand_slug', to: 'products#brand', as: :brand_landing
  get '/categoria/:category_slug', to: 'products#category', as: :category_landing
  get '/serie/:series_slug', to: 'products#series', as: :series_landing
  # Hub agregado de toda la línea Tomica (todas las series Tomica %)
  get '/tomica', to: 'products#tomica_hub', as: :tomica_hub
  resources :products, only: [:show] do
    collection do
      get :recently_viewed
    end
    resources :reviews, only: [:create]
  end

  # Shopping Cart routes
  resources :cart_items, only: %i[create update destroy]
  get '/cart', to: 'carts#show', as: :cart

  # Lista de deseos (sólo con sesión). :id es el id del producto.
  resources :favorites, only: %i[index create destroy], path: 'favoritos'

  # WhatsApp List (preorden alternativa por WhatsApp)
  get '/whatsapp-list', to: 'whatsapp_lists#show', as: :whatsapp_list
  post '/whatsapp-list/items', to: 'whatsapp_lists#add_item', as: :whatsapp_list_items
  patch '/whatsapp-list/items/:item_id', to: 'whatsapp_lists#update_item', as: :whatsapp_list_item
  delete '/whatsapp-list/items/:item_id', to: 'whatsapp_lists#remove_item'
  post '/whatsapp-list/send', to: 'whatsapp_lists#send_via_whatsapp', as: :send_whatsapp_list
  get '/lista/:code', to: 'whatsapp_lists#track', as: :track_whatsapp_list, constraints: { code: %r{WA-\d{4}-\d{4}}i }

  # Customer shipping addresses
  resources :shipping_addresses, only: %i[index new create edit update destroy] do
    member do
      patch :make_default
    end
  end

  # checkout process with multiple steps
  get '/checkout/step1', to: 'checkouts#step1', as: :checkout_step1
  post '/checkout/step1', to: 'checkouts#step1_submit'

  get '/checkout/step2', to: 'checkouts#step2', as: :checkout_step2
  post '/checkout/step2', to: 'checkouts#step2_submit'

  get '/checkout/step3', to: 'checkouts#step3', as: :checkout_step3
  post '/checkout/complete', to: 'checkouts#complete', as: :checkout_complete

  get '/checkout/thank_you', to: 'checkouts#thank_you', as: :checkout_thank_you

  # Mercado Pago Checkout Pro
  post '/checkout/mercado_pago/:order_id/pay', to: 'mercado_pago_payments#pay', as: :mercado_pago_pay
  get '/checkout/mercado_pago/return', to: 'mercado_pago_payments#back', as: :mercado_pago_return
  post '/webhooks/mercado_pago', to: 'webhooks/mercado_pago#create', as: :webhooks_mercado_pago

  # Customer orders
  resources :orders, only: %i[index show] do
    member do
      get :summary
    end
  end

  # Static pages
  get '/aviso-de-privacidad', to: 'pages#privacy_notice', as: :privacy_notice
  get '/terminos-y-condiciones', to: 'pages#terms', as: :terms

  # Public blog
  get '/blog', to: 'posts#index', as: :blog
  get '/blog/:id', to: 'posts#show', as: :post
  resources :posts, only: [] do
    resources :comments, only: [:create]
  end

  namespace :api do
    namespace :v1 do
      # `exists` va antes de `resources` para que no lo capture products#show
      get 'products/exists', to: 'products#exists'
      resources :products, only: %i[index show create update]
      get 'catalog', to: 'catalog#index'
      resources :users, only: [:create]
      get 'users/exists', to: 'users#exists'
      resources :purchase_orders, only: [:create]
      resources :sales_orders, only: %i[create update] do
        member do
          post :recalculate_and_pay
          post :ensure_payment
        end
      end
      # Pagos asociados a Sale Orders
      resources :sales_orders, only: [] do
        resources :payments, only: [:create]
      end
      # Items via API
      resources :purchase_order_items, only: [:create] do
        collection do
          post :batch
        end
      end
      resources :sale_order_items, only: [:create] do
        collection do
          post :batch
        end
      end
    end
  end

  # Health check (lightweight; avoids hitting DB on boot)
  get 'up' => 'health#show', as: :rails_health_check

  # Sitemap for search engines (dynamically generated)
  get 'sitemap.xml', to: 'sitemaps#show', as: :sitemap, defaults: { format: :xml }

  # Robots.txt — dynamic so the Sitemap line uses the request's absolute URL
  get 'robots.txt', to: 'robots#show', as: :robots, defaults: { format: :text }

  # Public-facing root (if any)
  root 'home#index'
end
