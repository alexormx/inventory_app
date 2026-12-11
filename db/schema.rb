# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.0].define(version: 2026_12_11_040000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pg_trgm"

  create_table "action_text_rich_texts", force: :cascade do |t|
    t.string "name", null: false
    t.text "body"
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["record_type", "record_id", "name"], name: "index_action_text_rich_texts_uniqueness", unique: true
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "api_keys", force: :cascade do |t|
    t.string "name", null: false
    t.string "token_digest", null: false
    t.string "token_prefix", null: false
    t.string "scopes", default: [], null: false, array: true
    t.bigint "created_by_id", null: false
    t.datetime "last_used_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_api_keys_on_created_by_id"
    t.index ["token_digest"], name: "index_api_keys_on_token_digest", unique: true
  end

  create_table "blocked_attempts", force: :cascade do |t|
    t.string "ip_address", null: false
    t.string "country"
    t.string "kind", null: false
    t.string "reason", null: false
    t.integer "attempts_count", default: 0, null: false
    t.datetime "last_attempt_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ip_address", "kind", "reason"], name: "index_blocked_attempts_on_ip_address_and_kind_and_reason", unique: true
    t.index ["last_attempt_at"], name: "index_blocked_attempts_on_last_attempt_at"
  end

  create_table "canceled_order_items", force: :cascade do |t|
    t.string "sale_order_id", null: false
    t.integer "product_id", null: false
    t.integer "canceled_quantity", null: false
    t.decimal "sale_price_at_cancellation", precision: 10, scale: 2, null: false
    t.text "cancellation_reason"
    t.datetime "canceled_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_id"], name: "index_canceled_order_items_on_product_id"
  end

  create_table "cart_inventory_holds", force: :cascade do |t|
    t.bigint "shopping_cart_id", null: false
    t.bigint "inventory_id", null: false
    t.bigint "shopping_cart_item_id"
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_cart_inventory_holds_on_expires_at"
    t.index ["inventory_id"], name: "index_cart_inventory_holds_on_inventory_id", unique: true
    t.index ["shopping_cart_id"], name: "index_cart_inventory_holds_on_shopping_cart_id"
    t.index ["shopping_cart_item_id"], name: "index_cart_inventory_holds_on_shopping_cart_item_id"
  end

  create_table "cart_items", force: :cascade do |t|
    t.integer "product_id", null: false
    t.integer "quantity"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_id"], name: "index_cart_items_on_product_id"
  end

  create_table "cart_session_imports", force: :cascade do |t|
    t.bigint "shopping_cart_id", null: false
    t.string "import_key_digest", null: false
    t.string "source_payload_digest", null: false
    t.jsonb "source_payload", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["import_key_digest"], name: "index_cart_session_imports_on_import_key_digest", unique: true
    t.index ["shopping_cart_id"], name: "index_cart_session_imports_on_shopping_cart_id"
    t.check_constraint "octet_length(source_payload::text) <= 8192", name: "cart_session_imports_payload_bounded"
  end

  create_table "category_attribute_templates", force: :cascade do |t|
    t.string "category", null: false
    t.jsonb "attributes_schema", default: [], null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active"], name: "index_category_attribute_templates_on_active"
    t.index ["category"], name: "index_category_attribute_templates_on_category", unique: true
  end

  create_table "collectible_ai_lookups", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.integer "status", default: 0, null: false
    t.jsonb "result"
    t.text "error_message"
    t.string "ai_model"
    t.integer "tokens_input"
    t.integer "tokens_output"
    t.integer "web_search_calls"
    t.integer "estimated_cost_cents"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "hints"
    t.boolean "vision_used", default: false, null: false
    t.string "photo_roles", default: [], null: false, array: true
    t.bigint "product_id"
    t.index ["created_at"], name: "index_collectible_ai_lookups_on_created_at"
    t.index ["product_id"], name: "index_collectible_ai_lookups_on_product_id"
    t.index ["user_id"], name: "index_collectible_ai_lookups_on_user_id"
  end

  create_table "collectible_lookup_sources", force: :cascade do |t|
    t.string "name", null: false
    t.string "domain", null: false
    t.integer "purpose", default: 0, null: false
    t.string "category"
    t.string "search_url"
    t.text "notes"
    t.boolean "active", default: true, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["purpose", "active"], name: "index_collectible_lookup_sources_on_purpose_and_active"
  end

  create_table "comments", force: :cascade do |t|
    t.bigint "post_id", null: false
    t.bigint "user_id", null: false
    t.text "body", null: false
    t.integer "status", default: 0, null: false
    t.datetime "approved_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["post_id", "status"], name: "index_comments_on_post_id_and_status"
    t.index ["post_id"], name: "index_comments_on_post_id"
    t.index ["status"], name: "index_comments_on_status"
    t.index ["user_id"], name: "index_comments_on_user_id"
  end

  create_table "email_logs", force: :cascade do |t|
    t.string "to"
    t.string "cc"
    t.string "bcc"
    t.string "from"
    t.string "subject"
    t.string "mailer"
    t.string "mailer_action"
    t.string "sale_order_id"
    t.text "html_body"
    t.text "text_body"
    t.string "status", default: "sending", null: false
    t.datetime "sent_at"
    t.string "message_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_email_logs_on_created_at"
    t.index ["message_id"], name: "index_email_logs_on_message_id"
    t.index ["sale_order_id"], name: "index_email_logs_on_sale_order_id"
    t.index ["status"], name: "index_email_logs_on_status"
  end

  create_table "favorites", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "product_id", null: false
    t.string "source", default: "heart", null: false
    t.datetime "removed_at"
    t.string "removal_reason"
    t.string "sale_order_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_id", "removed_at"], name: "index_favorites_on_product_id_and_removed_at"
    t.index ["product_id"], name: "index_favorites_on_product_id"
    t.index ["user_id", "product_id"], name: "index_favorites_open_per_user_product", unique: true, where: "(removed_at IS NULL)"
    t.index ["user_id"], name: "index_favorites_on_user_id"
  end

  create_table "inventories", force: :cascade do |t|
    t.integer "product_id", null: false
    t.string "purchase_order_id"
    t.string "sale_order_id"
    t.decimal "purchase_cost", precision: 10, scale: 2, null: false
    t.decimal "sold_price", precision: 10, scale: 2
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "status_changed_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.integer "purchase_order_item_id"
    t.integer "status", default: 0, null: false
    t.integer "sale_order_item_id"
    t.string "source"
    t.string "adjustment_reference"
    t.bigint "inventory_location_id"
    t.integer "item_condition", default: 0, null: false
    t.decimal "selling_price", precision: 10, scale: 2
    t.date "purchase_date"
    t.index ["adjustment_reference"], name: "index_inventories_on_adjustment_reference"
    t.index ["inventory_location_id", "status"], name: "index_inventories_on_inventory_location_id_and_status"
    t.index ["inventory_location_id"], name: "index_inventories_on_inventory_location_id"
    t.index ["item_condition"], name: "index_inventories_on_item_condition"
    t.index ["product_id", "status"], name: "index_inventories_on_product_id_and_status"
    t.index ["product_id"], name: "index_inventories_on_product_id"
    t.index ["purchase_date"], name: "index_inventories_on_purchase_date"
    t.index ["purchase_order_id"], name: "index_inventories_on_purchase_order_id"
    t.index ["purchase_order_item_id"], name: "index_inventories_on_purchase_order_item_id"
    t.index ["sale_order_id"], name: "index_inventories_on_sale_order_id"
    t.index ["sale_order_item_id"], name: "index_inventories_on_sale_order_item_id"
    t.index ["source"], name: "index_inventories_on_source"
  end

  create_table "inventory_adjustment_entries", force: :cascade do |t|
    t.integer "inventory_adjustment_line_id", null: false
    t.integer "inventory_id", null: false
    t.string "action", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["inventory_adjustment_line_id"], name: "idx_adj_entries_line"
    t.index ["inventory_id"], name: "index_inventory_adjustment_entries_on_inventory_id"
  end

  create_table "inventory_adjustment_lines", force: :cascade do |t|
    t.integer "inventory_adjustment_id", null: false
    t.integer "product_id", null: false
    t.integer "quantity", null: false
    t.string "reason"
    t.decimal "unit_cost", precision: 10, scale: 2
    t.text "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "direction", default: "increase", null: false
    t.integer "item_condition", default: 0, null: false
    t.decimal "selling_price", precision: 10, scale: 2
    t.index ["direction"], name: "index_inventory_adjustment_lines_on_direction"
    t.index ["inventory_adjustment_id"], name: "index_inventory_adjustment_lines_on_inventory_adjustment_id"
    t.index ["item_condition"], name: "index_inventory_adjustment_lines_on_item_condition"
    t.index ["product_id"], name: "index_inventory_adjustment_lines_on_product_id"
  end

  create_table "inventory_adjustments", force: :cascade do |t|
    t.string "status", default: "draft", null: false
    t.string "adjustment_type", default: "audit", null: false
    t.datetime "found_at"
    t.string "reference"
    t.text "note"
    t.integer "user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "applied_at"
    t.integer "applied_by_id"
    t.datetime "reversed_at"
    t.integer "reversed_by_id"
    t.index ["adjustment_type"], name: "index_inventory_adjustments_on_adjustment_type"
    t.index ["applied_at"], name: "index_inventory_adjustments_on_applied_at"
    t.index ["found_at"], name: "index_inventory_adjustments_on_found_at"
    t.index ["reversed_at"], name: "index_inventory_adjustments_on_reversed_at"
  end

  create_table "inventory_assignment_logs", force: :cascade do |t|
    t.string "sale_order_id"
    t.bigint "sale_order_item_id"
    t.bigint "product_id"
    t.bigint "inventory_id"
    t.datetime "assigned_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.integer "assignment_type", default: 0, null: false
    t.string "triggered_by", default: "system", null: false
    t.text "notes"
    t.integer "quantity_assigned", default: 1
    t.integer "quantity_pending", default: 0
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["assigned_at"], name: "index_inventory_assignment_logs_on_assigned_at"
    t.index ["assignment_type"], name: "index_inventory_assignment_logs_on_assignment_type"
    t.index ["inventory_id"], name: "index_inventory_assignment_logs_on_inventory_id"
    t.index ["product_id"], name: "index_inventory_assignment_logs_on_product_id"
    t.index ["sale_order_id"], name: "index_inventory_assignment_logs_on_sale_order_id"
    t.index ["sale_order_item_id"], name: "index_inventory_assignment_logs_on_sale_order_item_id"
    t.index ["triggered_by"], name: "index_inventory_assignment_logs_on_triggered_by"
  end

  create_table "inventory_events", force: :cascade do |t|
    t.bigint "inventory_id", null: false
    t.integer "product_id", null: false
    t.string "event_type", null: false
    t.decimal "previous_purchase_cost", precision: 10, scale: 2
    t.decimal "new_purchase_cost", precision: 10, scale: 2
    t.decimal "previous_sold_price", precision: 10, scale: 2
    t.decimal "new_sold_price", precision: 10, scale: 2
    t.string "previous_sale_order_id"
    t.string "new_sale_order_id"
    t.json "metadata", default: {}, null: false
    t.datetime "created_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.index ["created_at"], name: "index_inventory_events_on_created_at"
    t.index ["event_type"], name: "index_inventory_events_on_event_type"
    t.index ["inventory_id"], name: "index_inventory_events_on_inventory_id"
    t.index ["product_id"], name: "index_inventory_events_on_product_id"
  end

  create_table "inventory_locations", force: :cascade do |t|
    t.string "name", null: false
    t.string "code", null: false
    t.string "location_type", null: false
    t.text "description"
    t.bigint "parent_id"
    t.integer "position", default: 0
    t.boolean "active", default: true, null: false
    t.integer "depth", default: 0, null: false
    t.string "path_cache"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "receiving", default: false, null: false
    t.index ["active"], name: "index_inventory_locations_on_active"
    t.index ["code"], name: "index_inventory_locations_on_code", unique: true
    t.index ["location_type"], name: "index_inventory_locations_on_location_type"
    t.index ["parent_id", "position"], name: "index_inventory_locations_on_parent_id_and_position"
    t.index ["parent_id"], name: "index_inventory_locations_on_parent_id"
    t.index ["receiving"], name: "index_inventory_locations_one_receiving", unique: true, where: "receiving"
  end

  create_table "location_assignment_draft_lines", force: :cascade do |t|
    t.bigint "location_assignment_draft_id", null: false
    t.bigint "product_id", null: false
    t.integer "quantity", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["location_assignment_draft_id", "product_id"], name: "index_la_draft_lines_on_draft_and_product", unique: true
    t.index ["location_assignment_draft_id"], name: "index_la_draft_lines_on_draft"
    t.index ["product_id"], name: "index_location_assignment_draft_lines_on_product_id"
  end

  create_table "location_assignment_drafts", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "inventory_location_id"
    t.datetime "last_assigned_at"
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_location_assignment_drafts_on_expires_at"
    t.index ["inventory_location_id"], name: "index_location_assignment_drafts_on_inventory_location_id"
    t.index ["user_id"], name: "index_location_assignment_drafts_on_user_id", unique: true
  end

  create_table "location_types", force: :cascade do |t|
    t.string "name", null: false
    t.string "code", null: false
    t.string "icon", default: "bi-geo-alt"
    t.string "color", default: "secondary"
    t.integer "position", default: 0
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active"], name: "index_location_types_on_active"
    t.index ["code"], name: "index_location_types_on_code", unique: true
    t.index ["position"], name: "index_location_types_on_position"
  end

  create_table "maintenance_runs", force: :cascade do |t|
    t.string "job_name", null: false
    t.string "status", default: "queued", null: false
    t.text "stats"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.text "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_maintenance_runs_on_created_at"
    t.index ["job_name"], name: "index_maintenance_runs_on_job_name"
    t.index ["status"], name: "index_maintenance_runs_on_status"
  end

  create_table "newsletter_subscribers", force: :cascade do |t|
    t.string "email"
    t.datetime "subscribed_at"
    t.datetime "unsubscribed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "ip_address"
    t.index ["email"], name: "index_newsletter_subscribers_on_email", unique: true
    t.index ["ip_address"], name: "index_newsletter_subscribers_on_ip_address"
  end

  create_table "order_shipping_addresses", force: :cascade do |t|
    t.bigint "source_shipping_address_id"
    t.string "full_name", null: false
    t.string "line1", null: false
    t.string "line2"
    t.string "city", null: false
    t.string "state"
    t.string "postal_code", null: false
    t.string "country", null: false
    t.string "shipping_method", null: false
    t.json "raw_address_json", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "sale_order_id"
    t.index ["sale_order_id"], name: "index_order_shipping_addresses_on_sale_order_id", unique: true
    t.index ["shipping_method"], name: "index_order_shipping_addresses_on_shipping_method"
    t.index ["source_shipping_address_id"], name: "index_order_shipping_addresses_on_source_shipping_address_id"
  end

  create_table "payment_methods", force: :cascade do |t|
    t.string "name", null: false
    t.string "code", null: false
    t.text "description"
    t.text "instructions"
    t.boolean "active", default: true, null: false
    t.integer "position", default: 0
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "account_number"
    t.string "account_holder"
    t.string "bank_name"
    t.index ["active"], name: "index_payment_methods_on_active"
    t.index ["code"], name: "index_payment_methods_on_code", unique: true
    t.index ["position"], name: "index_payment_methods_on_position"
  end

  create_table "payments", force: :cascade do |t|
    t.decimal "amount", precision: 10, scale: 2, null: false
    t.string "status", default: "Pending", null: false
    t.date "paid_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "sale_order_id", null: false
    t.integer "payment_method"
    t.string "provider_preference_id"
    t.string "provider_payment_id"
    t.string "provider_status"
    t.string "provider_status_detail"
    t.string "provider_payment_type"
    t.boolean "provider_live_mode"
    t.string "provider_ticket_url"
    t.date "refunded_at"
    t.index ["provider_payment_id"], name: "index_payments_on_provider_payment_id", unique: true, where: "(provider_payment_id IS NOT NULL)"
    t.index ["refunded_at"], name: "index_payments_on_refunded_at"
    t.index ["sale_order_id"], name: "index_payments_on_sale_order_id"
  end

  create_table "postal_codes", force: :cascade do |t|
    t.string "cp", limit: 5, null: false
    t.string "state", null: false
    t.string "municipality", null: false
    t.string "settlement", null: false
    t.string "settlement_type"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["cp", "settlement"], name: "index_postal_codes_on_cp_and_settlement"
    t.index ["cp"], name: "index_postal_codes_on_cp"
  end

  create_table "posts", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "title", null: false
    t.string "slug", null: false
    t.text "excerpt"
    t.text "meta_description"
    t.integer "status", default: 0, null: false
    t.datetime "published_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "editor_mode", default: 0, null: false
    t.integer "views_count", default: 0, null: false
    t.index ["published_at"], name: "index_posts_on_published_at"
    t.index ["slug"], name: "index_posts_on_slug", unique: true
    t.index ["status"], name: "index_posts_on_status"
    t.index ["user_id"], name: "index_posts_on_user_id"
  end

  create_table "preorder_reservations", force: :cascade do |t|
    t.integer "product_id", null: false
    t.integer "user_id", null: false
    t.text "sale_order_id"
    t.integer "quantity", null: false
    t.integer "status", default: 0, null: false
    t.datetime "reserved_at", null: false
    t.datetime "assigned_at"
    t.datetime "completed_at"
    t.datetime "cancelled_at"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "sale_order_item_id"
    t.index ["product_id", "status", "reserved_at"], name: "idx_preorders_fifo"
    t.index ["product_id"], name: "index_preorder_reservations_on_product_id"
    t.index ["sale_order_id"], name: "index_preorder_reservations_on_sale_order_id"
    t.index ["sale_order_item_id"], name: "index_preorder_reservations_on_sale_order_item_id"
    t.index ["user_id"], name: "index_preorder_reservations_on_user_id"
  end

  create_table "product_catalog_reviews", force: :cascade do |t|
    t.bigint "product_id", null: false
    t.bigint "reviewed_by_id"
    t.string "review_mode"
    t.text "notes"
    t.datetime "reviewed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_id"], name: "index_product_catalog_reviews_on_product_id", unique: true
    t.index ["reviewed_by_id"], name: "index_product_catalog_reviews_on_reviewed_by_id"
  end

  create_table "product_description_drafts", force: :cascade do |t|
    t.bigint "product_id", null: false
    t.string "status", default: "queued", null: false
    t.text "draft_content"
    t.jsonb "draft_attributes", default: {}
    t.text "original_description"
    t.jsonb "original_attributes", default: {}
    t.jsonb "structured_output", default: {}
    t.jsonb "warnings", default: []
    t.jsonb "source_snapshot", default: {}
    t.decimal "confidence_score", precision: 3, scale: 2
    t.string "ai_provider"
    t.string "ai_model"
    t.string "prompt_version"
    t.text "prompt_used"
    t.integer "tokens_input"
    t.integer "tokens_output"
    t.integer "estimated_cost_cents"
    t.text "error_message"
    t.datetime "generated_at"
    t.datetime "published_at"
    t.bigint "published_by_id"
    t.text "admin_notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_product_description_drafts_on_created_at"
    t.index ["product_id", "status"], name: "index_product_description_drafts_on_product_id_and_status"
    t.index ["product_id"], name: "index_product_description_drafts_on_product_id"
    t.index ["published_by_id"], name: "index_product_description_drafts_on_published_by_id"
    t.index ["status"], name: "index_product_description_drafts_on_status"
  end

  create_table "products", force: :cascade do |t|
    t.string "product_sku", null: false
    t.string "barcode"
    t.string "product_name", null: false
    t.string "brand", null: false
    t.string "category", null: false
    t.integer "reorder_point", default: 0, null: false
    t.decimal "selling_price", precision: 10, scale: 2, null: false
    t.decimal "maximum_discount", precision: 10, scale: 2, null: false
    t.integer "discount_limited_stock", default: 0, null: false
    t.decimal "minimum_price", precision: 10, scale: 2, null: false
    t.boolean "backorder_allowed", default: false
    t.boolean "preorder_available", default: false
    t.string "status", default: "draft", null: false
    t.text "product_images"
    t.text "custom_attributes", default: "{}"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "weight_gr", precision: 10, scale: 2, default: "50.0", null: false
    t.decimal "length_cm", precision: 10, scale: 2, default: "8.0", null: false
    t.decimal "width_cm", precision: 10, scale: 2, default: "4.0", null: false
    t.decimal "height_cm", precision: 10, scale: 2, default: "4.0", null: false
    t.integer "preferred_supplier_id"
    t.integer "last_supplier_id"
    t.integer "total_purchase_quantity", default: 0, null: false
    t.decimal "total_purchase_value", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "average_purchase_cost", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "last_purchase_cost", precision: 10, scale: 2, default: "0.0", null: false
    t.date "last_purchase_date"
    t.integer "total_sales_quantity", default: 0, null: false
    t.decimal "average_sales_price", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "last_sales_price", precision: 10, scale: 2, default: "0.0", null: false
    t.date "last_sales_date"
    t.decimal "total_sales_value", precision: 10, scale: 2, default: "0.0", null: false
    t.integer "total_purchase_order", default: 0, null: false
    t.integer "total_sales_order", default: 0, null: false
    t.integer "total_units_sold", default: 0, null: false
    t.decimal "current_profit", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "current_inventory_value", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "projected_sales_value", precision: 15, scale: 2, default: "0.0", null: false
    t.decimal "projected_profit", precision: 15, scale: 2, default: "0.0", null: false
    t.string "slug"
    t.string "whatsapp_code"
    t.text "description"
    t.string "supplier_product_code"
    t.date "launch_date"
    t.boolean "discontinued", default: false, null: false
    t.text "highlights", default: "[]"
    t.text "seo_keywords", default: "[]"
    t.string "series"
    t.bigint "primary_product_image_attachment_id"
    t.string "package_type"
    t.string "scale"
    t.boolean "show_scale_publicly", default: true, null: false
    t.boolean "auto_paused", default: false, null: false
    t.datetime "auto_paused_at"
    t.datetime "first_published_at"
    t.datetime "republished_at"
    t.datetime "first_stocked_at"
    t.datetime "restocked_at"
    t.index "lower((product_name)::text)", name: "index_products_on_lower_product_name"
    t.index ["auto_paused"], name: "index_products_on_auto_paused", where: "auto_paused"
    t.index ["brand"], name: "index_products_on_brand"
    t.index ["brand"], name: "index_products_on_brand_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["category"], name: "index_products_on_category"
    t.index ["category"], name: "index_products_on_category_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["discontinued"], name: "index_products_on_discontinued"
    t.index ["first_published_at"], name: "index_products_on_first_published_at"
    t.index ["last_supplier_id"], name: "index_products_on_last_supplier_id"
    t.index ["launch_date"], name: "index_products_on_launch_date"
    t.index ["package_type"], name: "index_products_on_package_type"
    t.index ["preferred_supplier_id"], name: "index_products_on_preferred_supplier_id"
    t.index ["primary_product_image_attachment_id"], name: "index_products_on_primary_product_image_attachment_id"
    t.index ["product_name"], name: "index_products_on_product_name"
    t.index ["product_name"], name: "index_products_on_product_name_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["product_sku"], name: "index_products_on_product_sku", unique: true
    t.index ["republished_at"], name: "index_products_on_republished_at"
    t.index ["restocked_at"], name: "index_products_on_restocked_at"
    t.index ["scale"], name: "index_products_on_scale"
    t.index ["series"], name: "index_products_on_series"
    t.index ["series"], name: "index_products_on_series_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["slug"], name: "index_products_on_slug", unique: true
    t.index ["whatsapp_code"], name: "index_products_on_whatsapp_code"
  end

  create_table "purchase_order_items", force: :cascade do |t|
    t.string "purchase_order_id", null: false
    t.integer "product_id", null: false
    t.integer "quantity", null: false
    t.decimal "unit_cost", precision: 10, scale: 2, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "unit_additional_cost", precision: 10, scale: 2
    t.decimal "unit_compose_cost", precision: 10, scale: 2
    t.decimal "unit_compose_cost_in_mxn", precision: 10, scale: 2
    t.decimal "total_line_volume", precision: 10, scale: 2
    t.decimal "total_line_weight", precision: 10, scale: 2
    t.decimal "total_line_cost", precision: 10, scale: 2
    t.decimal "total_line_cost_in_mxn", precision: 10, scale: 2
    t.index ["product_id"], name: "index_purchase_order_items_on_product_id"
    t.index ["purchase_order_id"], name: "index_purchase_order_items_on_purchase_order_id"
  end

  create_table "purchase_orders", id: :string, force: :cascade do |t|
    t.integer "user_id", null: false
    t.date "order_date", null: false
    t.date "expected_delivery_date", null: false
    t.date "actual_delivery_date"
    t.decimal "subtotal", precision: 10, scale: 2, null: false
    t.decimal "total_order_cost", precision: 10, scale: 2, null: false
    t.string "status", null: false
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "shipping_cost", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "tax_cost", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "other_cost", precision: 10, scale: 2, default: "0.0", null: false
    t.string "currency", default: "MXN", null: false
    t.decimal "exchange_rate", precision: 10, scale: 4, default: "1.0", null: false
    t.decimal "total_cost", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "total_cost_mxn", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "total_volume", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "total_weight", precision: 10, scale: 2, default: "0.0", null: false
    t.string "kind", default: "regular", null: false
    t.datetime "costs_distributed_at"
    t.index ["costs_distributed_at"], name: "index_purchase_orders_on_costs_distributed_at"
    t.index ["kind"], name: "index_purchase_orders_on_kind"
    t.index ["user_id"], name: "index_purchase_orders_on_user_id"
  end

  create_table "reviews", force: :cascade do |t|
    t.bigint "product_id", null: false
    t.bigint "user_id", null: false
    t.integer "rating", null: false
    t.string "title"
    t.text "body", null: false
    t.integer "status", default: 0, null: false
    t.boolean "verified_purchase", default: false, null: false
    t.datetime "approved_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_id", "status"], name: "index_reviews_on_product_id_and_status"
    t.index ["product_id", "user_id"], name: "index_reviews_on_product_id_and_user_id", unique: true
    t.index ["product_id"], name: "index_reviews_on_product_id"
    t.index ["status"], name: "index_reviews_on_status"
    t.index ["user_id"], name: "index_reviews_on_user_id"
  end

  create_table "sale_order_items", force: :cascade do |t|
    t.string "sale_order_id", null: false
    t.integer "product_id", null: false
    t.integer "quantity"
    t.decimal "unit_cost", precision: 10, scale: 2, null: false
    t.decimal "unit_discount", precision: 10, scale: 2, default: "0.0"
    t.decimal "unit_final_price", precision: 10, scale: 2
    t.decimal "total_line_cost", precision: 10, scale: 2
    t.decimal "total_line_volume", precision: 10, scale: 2
    t.decimal "total_line_weight", precision: 10, scale: 2
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "preorder_quantity", default: 0, null: false
    t.integer "backordered_quantity", default: 0, null: false
    t.integer "item_condition", default: 0, null: false
    t.decimal "unit_selling_price", precision: 10, scale: 2
    t.integer "assigned_quantity", default: 0, null: false
    t.decimal "unit_acquisition_cost", precision: 10, scale: 2
    t.index ["assigned_quantity"], name: "index_sale_order_items_on_assigned_quantity"
    t.index ["backordered_quantity"], name: "index_sale_order_items_on_backordered_quantity"
    t.index ["item_condition"], name: "index_sale_order_items_on_item_condition"
    t.index ["preorder_quantity"], name: "index_sale_order_items_on_preorder_quantity"
    t.index ["product_id"], name: "index_sale_order_items_on_product_id"
    t.index ["sale_order_id"], name: "index_sale_order_items_on_sale_order_id"
    t.index ["unit_acquisition_cost"], name: "index_sale_order_items_on_unit_acquisition_cost"
  end

  create_table "sale_orders", id: :string, force: :cascade do |t|
    t.integer "user_id", null: false
    t.date "order_date", null: false
    t.decimal "subtotal", precision: 10, scale: 2, null: false
    t.decimal "tax_rate", precision: 5, scale: 2, null: false
    t.decimal "total_tax", precision: 10, scale: 2, null: false
    t.decimal "total_order_value", precision: 10, scale: 2, null: false
    t.decimal "discount", precision: 10, scale: 2
    t.string "status", null: false
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "shipping_cost", precision: 10, scale: 2, default: "0.0", null: false
    t.boolean "credit_override", default: false, null: false
    t.string "credit_terms"
    t.date "due_date"
    t.string "idempotency_key"
    t.string "origin"
    t.bigint "whatsapp_request_id"
    t.datetime "set_aside_at"
    t.index ["credit_override"], name: "index_sale_orders_on_credit_override"
    t.index ["due_date"], name: "index_sale_orders_on_due_date"
    t.index ["origin"], name: "index_sale_orders_on_origin"
    t.index ["user_id", "idempotency_key"], name: "index_sale_orders_on_user_and_idempotency", unique: true
    t.index ["user_id"], name: "index_sale_orders_on_user_id"
    t.index ["whatsapp_request_id"], name: "index_sale_orders_on_whatsapp_request_id"
  end

  create_table "shipments", force: :cascade do |t|
    t.string "tracking_number"
    t.string "carrier", null: false
    t.date "estimated_delivery", null: false
    t.date "actual_delivery"
    t.datetime "last_update", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "sale_order_id", null: false
    t.integer "status"
    t.decimal "shipping_cost", precision: 10, scale: 2, default: "0.0", null: false
    t.integer "delivery_type", default: 0, null: false
    t.index ["delivery_type"], name: "index_shipments_on_delivery_type"
    t.index ["sale_order_id"], name: "index_shipments_on_sale_order_id"
  end

  create_table "shipping_addresses", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "label", default: "Principal", null: false
    t.string "full_name", null: false
    t.string "line1", null: false
    t.string "line2"
    t.string "city", null: false
    t.string "state"
    t.string "postal_code", null: false
    t.string "country", default: "MX", null: false
    t.boolean "default", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "settlement"
    t.string "municipality"
    t.index ["postal_code"], name: "index_shipping_addresses_on_postal_code"
    t.index ["user_id", "default"], name: "index_shipping_addresses_on_user_id_and_default"
    t.index ["user_id"], name: "index_shipping_addresses_on_user_id"
  end

  create_table "shipping_methods", force: :cascade do |t|
    t.string "name", null: false
    t.string "code", null: false
    t.text "description"
    t.decimal "base_cost", precision: 10, scale: 2, default: "0.0"
    t.boolean "active", default: true, null: false
    t.integer "position", default: 0
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active"], name: "index_shipping_methods_on_active"
    t.index ["code"], name: "index_shipping_methods_on_code", unique: true
    t.index ["position"], name: "index_shipping_methods_on_position"
  end

  create_table "shopping_cart_items", force: :cascade do |t|
    t.bigint "shopping_cart_id", null: false
    t.bigint "product_id"
    t.bigint "product_reference", null: false
    t.integer "condition", default: 0, null: false
    t.integer "quantity", null: false
    t.string "product_name_snapshot"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_id"], name: "index_shopping_cart_items_on_product_id"
    t.index ["shopping_cart_id", "product_reference", "condition"], name: "index_cart_items_on_cart_product_ref_and_condition", unique: true
    t.index ["shopping_cart_id"], name: "index_shopping_cart_items_on_shopping_cart_id"
    t.check_constraint "quantity <= 100000", name: "shopping_cart_items_quantity_bounded"
    t.check_constraint "quantity > 0", name: "shopping_cart_items_quantity_positive"
  end

  create_table "shopping_carts", force: :cascade do |t|
    t.bigint "user_id"
    t.string "status", default: "active", null: false
    t.string "anonymous_token_digest"
    t.integer "lock_version", default: 0, null: false
    t.datetime "last_activity_at", null: false
    t.datetime "converted_at"
    t.datetime "closed_at"
    t.string "sale_order_id"
    t.bigint "merged_into_cart_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "checkout_notes"
    t.index ["anonymous_token_digest"], name: "index_shopping_carts_on_anon_token_digest", unique: true, where: "(anonymous_token_digest IS NOT NULL)"
    t.index ["last_activity_at"], name: "index_shopping_carts_on_last_activity_when_active", where: "((status)::text = 'active'::text)"
    t.index ["merged_into_cart_id"], name: "index_shopping_carts_on_merged_into_cart_id"
    t.index ["sale_order_id"], name: "index_shopping_carts_on_sale_order_id", unique: true
    t.index ["user_id", "created_at"], name: "index_shopping_carts_on_user_id_and_created_at"
    t.index ["user_id"], name: "index_shopping_carts_on_user_id"
    t.index ["user_id"], name: "index_shopping_carts_on_user_id_when_active", unique: true, where: "(((status)::text = 'active'::text) AND (user_id IS NOT NULL))"
    t.check_constraint "merged_into_cart_id IS NULL OR merged_into_cart_id <> id", name: "shopping_carts_no_self_merge"
    t.check_constraint "status::text = 'active'::text AND sale_order_id IS NULL AND converted_at IS NULL AND closed_at IS NULL AND merged_into_cart_id IS NULL OR status::text = 'converted'::text AND sale_order_id IS NOT NULL AND converted_at IS NOT NULL AND closed_at IS NOT NULL AND anonymous_token_digest IS NULL OR status::text = 'merged'::text AND merged_into_cart_id IS NOT NULL AND closed_at IS NOT NULL AND anonymous_token_digest IS NULL OR status::text = 'cleared'::text AND closed_at IS NOT NULL AND anonymous_token_digest IS NULL OR status::text = 'expired'::text AND closed_at IS NOT NULL AND anonymous_token_digest IS NULL", name: "shopping_carts_lifecycle_invariants"
  end

  create_table "site_settings", force: :cascade do |t|
    t.string "key", null: false
    t.string "value"
    t.string "value_type", default: "string", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_site_settings_on_key", unique: true
  end

  create_table "solid_queue_blocked_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.string "concurrency_key", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.index ["concurrency_key", "priority", "job_id"], name: "index_solid_queue_blocked_executions_for_release"
    t.index ["expires_at", "concurrency_key"], name: "index_solid_queue_blocked_executions_for_maintenance"
    t.index ["job_id"], name: "index_solid_queue_blocked_executions_on_job_id", unique: true
  end

  create_table "solid_queue_claimed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "process_id"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_claimed_executions_on_job_id", unique: true
    t.index ["process_id", "job_id"], name: "index_solid_queue_claimed_executions_on_process_id_and_job_id"
  end

  create_table "solid_queue_failed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.text "error"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_failed_executions_on_job_id", unique: true
  end

  create_table "solid_queue_jobs", force: :cascade do |t|
    t.string "queue_name", null: false
    t.string "class_name", null: false
    t.text "arguments"
    t.integer "priority", default: 0, null: false
    t.string "active_job_id"
    t.datetime "scheduled_at"
    t.datetime "finished_at"
    t.string "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active_job_id"], name: "index_solid_queue_jobs_on_active_job_id"
    t.index ["class_name"], name: "index_solid_queue_jobs_on_class_name"
    t.index ["finished_at"], name: "index_solid_queue_jobs_on_finished_at"
    t.index ["queue_name", "finished_at"], name: "index_solid_queue_jobs_for_filtering"
    t.index ["scheduled_at", "finished_at"], name: "index_solid_queue_jobs_for_alerting"
  end

  create_table "solid_queue_pauses", force: :cascade do |t|
    t.string "queue_name", null: false
    t.datetime "created_at", null: false
    t.index ["queue_name"], name: "index_solid_queue_pauses_on_queue_name", unique: true
  end

  create_table "solid_queue_processes", force: :cascade do |t|
    t.string "kind", null: false
    t.datetime "last_heartbeat_at", null: false
    t.bigint "supervisor_id"
    t.integer "pid", null: false
    t.string "hostname"
    t.text "metadata"
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.index ["last_heartbeat_at"], name: "index_solid_queue_processes_on_last_heartbeat_at"
    t.index ["name", "supervisor_id"], name: "index_solid_queue_processes_on_name_and_supervisor_id", unique: true
    t.index ["supervisor_id"], name: "index_solid_queue_processes_on_supervisor_id"
  end

  create_table "solid_queue_ready_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_ready_executions_on_job_id", unique: true
    t.index ["priority", "job_id"], name: "index_solid_queue_poll_all"
    t.index ["queue_name", "priority", "job_id"], name: "index_solid_queue_poll_by_queue"
  end

  create_table "solid_queue_recurring_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "task_key", null: false
    t.datetime "run_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_recurring_executions_on_job_id", unique: true
    t.index ["task_key", "run_at"], name: "index_solid_queue_recurring_executions_on_task_key_and_run_at", unique: true
  end

  create_table "solid_queue_recurring_tasks", force: :cascade do |t|
    t.string "key", null: false
    t.string "schedule", null: false
    t.string "command", limit: 2048
    t.string "class_name"
    t.text "arguments"
    t.string "queue_name"
    t.integer "priority", default: 0
    t.boolean "static", default: true, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_solid_queue_recurring_tasks_on_key", unique: true
    t.index ["static"], name: "index_solid_queue_recurring_tasks_on_static"
  end

  create_table "solid_queue_scheduled_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "scheduled_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_scheduled_executions_on_job_id", unique: true
    t.index ["scheduled_at", "priority", "job_id"], name: "index_solid_queue_dispatch_all"
  end

  create_table "solid_queue_semaphores", force: :cascade do |t|
    t.string "key", null: false
    t.integer "value", default: 1, null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_solid_queue_semaphores_on_expires_at"
    t.index ["key", "value"], name: "index_solid_queue_semaphores_on_key_and_value"
    t.index ["key"], name: "index_solid_queue_semaphores_on_key", unique: true
  end

  create_table "supplier_catalog_items", force: :cascade do |t|
    t.string "source_key", default: "hlj", null: false
    t.string "external_sku", null: false
    t.string "barcode"
    t.string "supplier_product_code"
    t.bigint "product_id"
    t.string "canonical_name", null: false
    t.string "canonical_brand"
    t.string "canonical_category"
    t.string "canonical_series"
    t.string "canonical_item_type"
    t.date "canonical_release_date"
    t.decimal "canonical_price", precision: 10, scale: 2
    t.string "currency", default: "MXN", null: false
    t.string "canonical_status"
    t.string "source_url"
    t.string "main_image_url"
    t.text "image_urls", default: "[]", null: false
    t.text "description_raw"
    t.text "details_payload", default: "{}", null: false
    t.text "raw_payload", default: "{}", null: false
    t.string "content_checksum"
    t.boolean "needs_review", default: false, null: false
    t.datetime "last_seen_at"
    t.datetime "last_status_change_at"
    t.datetime "last_full_sync_at"
    t.datetime "source_last_synced_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "last_hlj_recent_added_at"
    t.datetime "last_hlj_recent_arrival_at"
    t.index ["barcode"], name: "index_supplier_catalog_items_on_barcode"
    t.index ["canonical_status"], name: "index_supplier_catalog_items_on_canonical_status"
    t.index ["last_hlj_recent_added_at"], name: "index_supplier_catalog_items_on_last_hlj_recent_added_at"
    t.index ["last_hlj_recent_arrival_at"], name: "index_supplier_catalog_items_on_last_hlj_recent_arrival_at"
    t.index ["last_seen_at"], name: "index_supplier_catalog_items_on_last_seen_at"
    t.index ["product_id"], name: "index_supplier_catalog_items_on_product_id"
    t.index ["source_key", "external_sku"], name: "idx_supplier_catalog_items_source_sku", unique: true
  end

  create_table "supplier_catalog_reviews", force: :cascade do |t|
    t.bigint "supplier_catalog_item_id", null: false
    t.bigint "reviewed_by_id"
    t.string "review_mode", null: false
    t.text "notes"
    t.datetime "reviewed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["reviewed_by_id"], name: "index_supplier_catalog_reviews_on_reviewed_by_id"
    t.index ["supplier_catalog_item_id", "review_mode"], name: "idx_supplier_catalog_reviews_item_mode", unique: true
    t.index ["supplier_catalog_item_id"], name: "index_supplier_catalog_reviews_on_supplier_catalog_item_id"
  end

  create_table "supplier_catalog_sources", force: :cascade do |t|
    t.bigint "supplier_catalog_item_id", null: false
    t.string "source", null: false
    t.string "external_id"
    t.string "source_url"
    t.string "fetch_status", default: "pending", null: false
    t.integer "last_http_status"
    t.text "last_error_message"
    t.text "image_urls", default: "[]", null: false
    t.text "normalized_payload", default: "{}", null: false
    t.text "raw_payload", default: "{}", null: false
    t.text "metadata", default: "{}", null: false
    t.string "content_checksum"
    t.datetime "last_seen_at"
    t.datetime "last_changed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["external_id"], name: "index_supplier_catalog_sources_on_external_id"
    t.index ["last_seen_at"], name: "index_supplier_catalog_sources_on_last_seen_at"
    t.index ["supplier_catalog_item_id", "source"], name: "idx_supplier_catalog_sources_item_source", unique: true
    t.index ["supplier_catalog_item_id"], name: "index_supplier_catalog_sources_on_supplier_catalog_item_id"
  end

  create_table "supplier_sync_runs", force: :cascade do |t|
    t.string "source", null: false
    t.string "mode", null: false
    t.string "status", default: "queued", null: false
    t.bigint "supplier_catalog_item_id"
    t.integer "processed_count", default: 0, null: false
    t.integer "created_count", default: 0, null: false
    t.integer "updated_count", default: 0, null: false
    t.integer "skipped_count", default: 0, null: false
    t.integer "error_count", default: 0, null: false
    t.datetime "started_at"
    t.datetime "finished_at"
    t.text "metadata", default: "{}", null: false
    t.text "error_samples", default: "[]", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["source", "mode", "created_at"], name: "idx_supplier_sync_runs_source_mode_created"
    t.index ["status"], name: "index_supplier_sync_runs_on_status"
    t.index ["supplier_catalog_item_id"], name: "index_supplier_sync_runs_on_supplier_catalog_item_id"
  end

  create_table "system_variables", force: :cascade do |t|
    t.string "name", null: false
    t.string "value"
    t.string "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_system_variables_on_name", unique: true
  end

  create_table "users", force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.string "role", default: "customer", null: false
    t.string "name"
    t.string "phone"
    t.string "address"
    t.string "tax_id"
    t.string "payment_terms"
    t.decimal "discount_rate", precision: 5, scale: 2, default: "0.0"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "created_offline"
    t.boolean "cookies_accepted"
    t.string "confirmation_token"
    t.datetime "confirmed_at"
    t.datetime "confirmation_sent_at"
    t.string "unconfirmed_email"
    t.string "api_token"
    t.boolean "credit_enabled", default: false, null: false
    t.string "default_credit_terms", default: "none", null: false
    t.decimal "credit_limit", precision: 12, scale: 2
    t.boolean "self_registered", default: false, null: false
    t.string "signup_ip"
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at"
    t.datetime "last_sign_in_at"
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.index ["api_token"], name: "index_users_on_api_token", unique: true
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["credit_enabled"], name: "index_users_on_credit_enabled"
    t.index ["default_credit_terms"], name: "index_users_on_default_credit_terms"
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["signup_ip"], name: "index_users_on_signup_ip"
  end

  create_table "visitor_logs", force: :cascade do |t|
    t.string "ip_address"
    t.text "user_agent"
    t.string "path"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "user_id"
    t.integer "visit_count"
    t.datetime "last_visited_at"
    t.string "country"
    t.string "region"
    t.string "city"
    t.float "latitude"
    t.float "longitude"
    t.string "referrer"
    t.index ["country"], name: "index_visitor_logs_on_country"
    t.index ["ip_address", "path", "user_id"], name: "index_visitor_logs_on_ip_path_user_id", unique: true
    t.index ["last_visited_at"], name: "index_visitor_logs_on_last_visited_at"
    t.index ["path"], name: "index_visitor_logs_on_path"
    t.index ["user_id"], name: "index_visitor_logs_on_user_id"
  end

  create_table "whatsapp_request_items", force: :cascade do |t|
    t.bigint "whatsapp_request_id", null: false
    t.bigint "product_id", null: false
    t.integer "quantity", default: 1, null: false
    t.decimal "unit_price_snapshot", precision: 12, scale: 2
    t.text "item_notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_id"], name: "index_whatsapp_request_items_on_product_id"
    t.index ["whatsapp_request_id", "product_id"], name: "idx_wa_request_items_unique", unique: true
    t.index ["whatsapp_request_id"], name: "index_whatsapp_request_items_on_whatsapp_request_id"
  end

  create_table "whatsapp_requests", force: :cascade do |t|
    t.string "code"
    t.integer "status", default: 0, null: false
    t.bigint "user_id"
    t.string "session_token"
    t.string "customer_name"
    t.string "customer_phone"
    t.string "customer_email"
    t.text "customer_notes"
    t.decimal "total_estimate", precision: 12, scale: 2, default: "0.0"
    t.datetime "sent_at"
    t.datetime "contacted_at"
    t.datetime "converted_at"
    t.string "sale_order_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_whatsapp_requests_on_code", unique: true
    t.index ["sale_order_id"], name: "idx_whatsapp_requests_sale_order"
    t.index ["session_token"], name: "index_whatsapp_requests_on_session_token"
    t.index ["status"], name: "index_whatsapp_requests_on_status"
    t.index ["user_id", "status"], name: "index_whatsapp_requests_on_user_id_and_status"
    t.index ["user_id"], name: "index_whatsapp_requests_on_user_id"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "api_keys", "users", column: "created_by_id"
  add_foreign_key "canceled_order_items", "products"
  add_foreign_key "canceled_order_items", "sale_orders"
  add_foreign_key "cart_inventory_holds", "inventories", on_delete: :cascade
  add_foreign_key "cart_inventory_holds", "shopping_cart_items", on_delete: :nullify
  add_foreign_key "cart_inventory_holds", "shopping_carts", on_delete: :cascade
  add_foreign_key "cart_items", "products"
  add_foreign_key "cart_session_imports", "shopping_carts", on_delete: :restrict
  add_foreign_key "collectible_ai_lookups", "products", on_delete: :nullify
  add_foreign_key "collectible_ai_lookups", "users", on_delete: :cascade
  add_foreign_key "comments", "posts"
  add_foreign_key "comments", "users"
  add_foreign_key "email_logs", "sale_orders", on_delete: :nullify
  add_foreign_key "favorites", "products", on_delete: :cascade
  add_foreign_key "favorites", "users", on_delete: :cascade
  add_foreign_key "inventories", "inventory_locations"
  add_foreign_key "inventories", "products"
  add_foreign_key "inventories", "purchase_orders"
  add_foreign_key "inventories", "sale_orders"
  add_foreign_key "inventory_assignment_logs", "inventories"
  add_foreign_key "inventory_assignment_logs", "products"
  add_foreign_key "inventory_assignment_logs", "sale_order_items"
  add_foreign_key "inventory_assignment_logs", "sale_orders"
  add_foreign_key "inventory_events", "inventories"
  add_foreign_key "inventory_events", "products"
  add_foreign_key "inventory_locations", "inventory_locations", column: "parent_id"
  add_foreign_key "location_assignment_draft_lines", "location_assignment_drafts"
  add_foreign_key "location_assignment_draft_lines", "products"
  add_foreign_key "location_assignment_drafts", "inventory_locations"
  add_foreign_key "location_assignment_drafts", "users"
  add_foreign_key "order_shipping_addresses", "sale_orders"
  add_foreign_key "payments", "sale_orders"
  add_foreign_key "posts", "users"
  add_foreign_key "preorder_reservations", "sale_order_items"
  add_foreign_key "product_catalog_reviews", "products"
  add_foreign_key "product_catalog_reviews", "users", column: "reviewed_by_id"
  add_foreign_key "product_description_drafts", "products"
  add_foreign_key "product_description_drafts", "users", column: "published_by_id"
  add_foreign_key "products", "users", column: "last_supplier_id"
  add_foreign_key "products", "users", column: "preferred_supplier_id"
  add_foreign_key "purchase_order_items", "products"
  add_foreign_key "purchase_order_items", "purchase_orders"
  add_foreign_key "purchase_orders", "users"
  add_foreign_key "reviews", "products"
  add_foreign_key "reviews", "users"
  add_foreign_key "sale_order_items", "products"
  add_foreign_key "sale_order_items", "sale_orders"
  add_foreign_key "sale_orders", "users"
  add_foreign_key "shipments", "sale_orders"
  add_foreign_key "shipping_addresses", "users"
  add_foreign_key "shopping_cart_items", "products", on_delete: :nullify
  add_foreign_key "shopping_cart_items", "shopping_carts"
  add_foreign_key "shopping_carts", "sale_orders"
  add_foreign_key "shopping_carts", "shopping_carts", column: "merged_into_cart_id"
  add_foreign_key "shopping_carts", "users"
  add_foreign_key "solid_queue_blocked_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_claimed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_failed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_ready_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_recurring_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_scheduled_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "supplier_catalog_items", "products"
  add_foreign_key "supplier_catalog_reviews", "supplier_catalog_items"
  add_foreign_key "supplier_catalog_reviews", "users", column: "reviewed_by_id"
  add_foreign_key "supplier_catalog_sources", "supplier_catalog_items"
  add_foreign_key "supplier_sync_runs", "supplier_catalog_items"
  add_foreign_key "visitor_logs", "users"
  add_foreign_key "whatsapp_request_items", "products"
  add_foreign_key "whatsapp_request_items", "whatsapp_requests"
  add_foreign_key "whatsapp_requests", "sale_orders"
  add_foreign_key "whatsapp_requests", "users"
end
