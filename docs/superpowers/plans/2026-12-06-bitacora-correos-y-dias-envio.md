# Bitácora de correos + días de envío — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Registrar en la base cada correo que la app envía (visible en Admin › Correos enviados y en la ficha del pedido), añadir el aviso de día de envío al correo "Recibimos tu pago" y avisar al cliente su número de guía (y reenviarlo si se corrige).

**Architecture:** `ApplicationMailer` etiqueta cada mensaje con cabeceras internas (origen y pedido). Un interceptor de ActionMailer crea un `EmailLog` en `sending` y borra esas cabeceras; un observer lo pasa a `sent`. Las pantallas admin leen `EmailLog`. Los días de envío salen de un PORO `ShippingSchedule`.

**Tech Stack:** Rails 8.0.1, ActionMailer (SMTP Brevo en prod, `:test` en specs), Devise 4.9.4 (`parent_mailer = 'ApplicationMailer'`), Kaminari, Bootstrap, RSpec + FactoryBot.

**Spec:** `docs/superpowers/specs/2026-12-06-bitacora-correos-y-dias-envio-design.md`

## Global Constraints

- Comandos Ruby: prefijo `~/.rvm/bin/rvm 3.2.3 do` (bare `bin/rails` usa Ruby 2.7).
- Postgres local puede estar apagado: pedir `! sudo service postgresql start`.
- BD de test: `RAILS_ENV=test bin/rails db:test:prepare` — **nunca** `db:prepare`, nunca comandos destructivos contra development.
- Nada en `app/` hace `require` de gems de :development/:test.
- `sale_orders.id` es **string**: `email_logs.sale_order_id` es string, FK `on_delete: :nullify`.
- Correos de Devise (`Devise::Mailer#*`): se registran **sin** `html_body` ni `text_body`.
- Un error al escribir la bitácora **nunca** impide ni retrasa el envío: `rescue StandardError` + `Rails.logger.error`.
- Cabeceras internas `X-Email-Log-Source` y `X-Email-Log-Sale-Order` no salen al destinatario.
- Textos de días de envío (exactos):
  - Correos/Sepomex: `Los envíos por Correos de México salen los sábados.`
  - FedEx/DHL: `Los envíos por FedEx y DHL salen los jueves.`
  - Recoger en tienda: `Te contactaremos para coordinar cuándo puedes pasar por él.`
- Se elimina la frase `Te notificaremos cuando tu pedido sea enviado.` de ambas plantillas de `payment_confirmation`.
- Remitente único: `soporte@pasatiempos.com.mx` (quitar el `default from` de `PreorderMailer`).
- Un registro en `sending` con más de 10 minutos se muestra como **No enviado**.

## Review Focus

1. Mailer que decide no enviar (`mercado_pago_ticket` sin ficha, `new_request_admin` sin correo de admin) → no debe quedar registro. *(Task 1, test `no registra cuando el mailer no envía`)*
2. Falla al guardar la bitácora → el correo sale igual. *(Task 1, test `envía aunque la bitácora falle`)*
3. Borrar un pedido con correos registrados (`SaleOrders::DestroyBlankOrder`) → se borra; los registros quedan con `sale_order_id` nulo. *(Task 1, test `sobrevive al borrado del pedido`)*
4. HTML del correo con `<script>` en el admin → se muestra dentro de `<iframe sandbox>` sin `allow-scripts`. *(Task 2, test `aísla el html en un iframe sandbox`)*
5. Pedidos importados por API con guía de relleno `A00000000MX` o capturados en el admin → ningún correo de guía. *(Task 5, test sin `idempotency_key`)*
6. Nombre de paquetería con mayúsculas/acentos ("CORREOS DE MÉXICO", "Fedex Express") y método sin snapshot → regla correcta / ambas líneas. *(Task 4, tests de `ShippingSchedule`)*

---

### Task 1: Modelo `EmailLog` y registro automático de envíos

**Files:**
- Create: `db/migrate/20261206010000_create_email_logs.rb`
- Create: `app/models/email_log.rb`
- Create: `app/mailers/email_logging/interceptor.rb`
- Create: `app/mailers/email_logging/observer.rb`
- Modify: `app/mailers/application_mailer.rb`
- Modify: `app/models/sale_order.rb` (asociación)
- Modify: `config/application.rb` (registrar interceptor/observer)
- Test: `spec/mailers/email_logging_spec.rb`, `spec/models/email_log_spec.rb`

**Interfaces:**
- Produces:
  - Tabla `email_logs`: `to:string`, `cc:string`, `bcc:string`, `from:string`, `subject:string`, `mailer:string`, `mailer_action:string`, `sale_order_id:string` (FK nullify, index), `html_body:text`, `text_body:text`, `status:string null:false default "sending"` (index), `sent_at:datetime`, `message_id:string` (index), timestamps (index en `created_at`).
  - `EmailLog` — `belongs_to :sale_order, optional: true`; `STALE_AFTER = 10.minutes`; `LABELS` hash `"Clase#acción" => "Etiqueta"` con: `OrderConfirmationMailer#order_confirmation` → "Confirmación de pedido", `#mercado_pago_ticket` → "Ficha de pago", `#payment_confirmation` → "Recibimos tu pago", `PreorderMailer#assigned` → "Preventa lista", `WhatsappRequestMailer#new_request_admin` → "Aviso de pedido WhatsApp", `Devise::Mailer#confirmation_instructions` → "Confirmar cuenta", `#reset_password_instructions` → "Restablecer contraseña", `#email_changed` → "Correo cambiado", `#password_change` → "Contraseña cambiada".
  - `EmailLog#label -> String` (LABELS o `"#{mailer}##{mailer_action}"`), `#display_status -> :sent | :failed | :sending`, `#body_stored? -> Boolean`, `EmailLog.recent` (orden `created_at desc`), `EmailLog.search(q)` (por `to` ILIKE o `sale_order_id` exacto), `EmailLog.with_display_status(status)` (`"sent"`, `"failed"` = `failed` o `sending` vencido, `"sending"` = sending no vencido).
  - `SaleOrder has_many :email_logs` (sin `dependent`: la FK nulifica).
  - `EmailLogging::Interceptor.delivering_email(message)` / `EmailLogging::Observer.delivered_email(message)`.

- [ ] **Step 1: Write the failing tests**

`spec/mailers/email_logging_spec.rb`:
```ruby
RSpec.describe 'Bitácora de correos', type: :mailer do
  let(:user) { create(:user, email: 'ana@example.com') }
  let(:order) { create(:sale_order, user: user) }

  it 'registra un correo de pedido como enviado y ligado al pedido' do
    mail = OrderConfirmationMailer.payment_confirmation(order).deliver_now
    log = EmailLog.last
    expect(log).to have_attributes(to: 'ana@example.com', mailer: 'OrderConfirmationMailer',
                                   mailer_action: 'payment_confirmation', sale_order_id: order.id,
                                   status: 'sent', subject: mail.subject)
    expect(log.sent_at).to be_present
    expect(log.html_body).to include('Recibimos tu pago')
    expect(log.label).to eq('Recibimos tu pago')
  end

  it 'no deja las cabeceras internas en el correo entregado' do
    OrderConfirmationMailer.payment_confirmation(order).deliver_now
    delivered = ActionMailer::Base.deliveries.last
    expect(delivered['X-Email-Log-Source']).to be_nil
    expect(delivered['X-Email-Log-Sale-Order']).to be_nil
  end

  it 'registra correos de Devise sin contenido' do
    user.send_reset_password_instructions
    log = EmailLog.find_by(mailer: 'Devise::Mailer', mailer_action: 'reset_password_instructions')
    expect(log.status).to eq('sent')
    expect(log.html_body).to be_nil
    expect(log.text_body).to be_nil
    expect(log.body_stored?).to be(false)
  end

  it 'no registra cuando el mailer no envía' do
    expect { OrderConfirmationMailer.mercado_pago_ticket(order).deliver_now }.not_to change(EmailLog, :count)
  end

  it 'envía aunque la bitácora falle' do
    allow(EmailLog).to receive(:create!).and_raise(ActiveRecord::StatementInvalid)
    expect { OrderConfirmationMailer.payment_confirmation(order).deliver_now }
      .to change { ActionMailer::Base.deliveries.size }.by(1)
  end

  it 'deja en sending el correo cuya entrega falla' do
    allow_any_instance_of(Mail::TestMailer).to receive(:deliver!).and_raise(Net::SMTPFatalError.new('boom'))
    expect { OrderConfirmationMailer.payment_confirmation(order).deliver_now }.to raise_error(Net::SMTPFatalError)
    expect(EmailLog.last.status).to eq('sending')
  end

  it 'sobrevive al borrado del pedido' do
    OrderConfirmationMailer.payment_confirmation(order).deliver_now
    log = EmailLog.last
    order.destroy!
    expect(log.reload.sale_order_id).to be_nil
  end
end
```

`spec/models/email_log_spec.rb`: `display_status` → `:sent` para `status: 'sent'`; `:sending` para `sending` creado hace 2 min; `:failed` para `sending` con `created_at: 11.minutes.ago`; `with_display_status('failed')` incluye el vencido y excluye el reciente; `search('ana@')` y `search(order.id)` encuentran el registro.

> Si `order.destroy!` falla en el factory por otras validaciones de borrado, usar `SaleOrders::DestroyBlankOrder` o `order.delete` — lo que se prueba es la FK nulificando.

- [ ] **Step 2: Run tests to verify they fail**

Run: `~/.rvm/bin/rvm 3.2.3 do bundle exec rspec spec/mailers/email_logging_spec.rb spec/models/email_log_spec.rb`
Expected: FAIL con `uninitialized constant EmailLog`.

- [ ] **Step 3: Migración + modelo**

Migración `CreateEmailLogs` con las columnas de Interfaces; `t.references :sale_order, type: :string, foreign_key: { on_delete: :nullify }`. Correr `~/.rvm/bin/rvm 3.2.3 do bin/rails db:migrate` (dev, no destructivo) y `RAILS_ENV=test ~/.rvm/bin/rvm 3.2.3 do bin/rails db:test:prepare`. Modelo `EmailLog` según Interfaces; `body_stored?` = `!mailer.to_s.start_with?('Devise::')`.

- [ ] **Step 4: Etiquetado en `ApplicationMailer`**

`after_action :tag_for_email_log` (privado): `headers['X-Email-Log-Source'] = "#{self.class.name}##{action_name}"`; y si `@sale_order` está presente, `headers['X-Email-Log-Sale-Order'] = @sale_order.id`.

- [ ] **Step 5: Interceptor y observer**

- `EmailLogging::Interceptor.delivering_email(message)`: lee y quita (`message[name] = nil`) ambas cabeceras; `message.add_message_id` si `message.message_id` es nil; separa `mailer`/`mailer_action` por `#`; crea `EmailLog.create!` con `to/cc/bcc` unidos por `", "`, `from`, `subject`, `sale_order_id`, `message_id`, y cuerpos solo si no es Devise (`html_body` = `message.html_part&.decoded` o `message.decoded` cuando `message.mime_type == 'text/html'`; `text_body` análogo con `text/plain`). Todo envuelto en `rescue StandardError => e` → `Rails.logger.error("[EmailLog] #{e.class}")`.
- `EmailLogging::Observer.delivered_email(message)`: `EmailLog.where(message_id: message.message_id, status: 'sending').update_all(status: 'sent', sent_at: Time.current, updated_at: Time.current)`, con el mismo rescue.
- Registrar en `config/application.rb`: `config.action_mailer.interceptors = %w[EmailLogging::Interceptor]` y `config.action_mailer.observers = %w[EmailLogging::Observer]`.
- `SaleOrder`: `has_many :email_logs`.

- [ ] **Step 6: Run tests to verify they pass**

Run: `~/.rvm/bin/rvm 3.2.3 do bundle exec rspec spec/mailers spec/models/email_log_spec.rb spec/models/sale_order_payment_email_spec.rb`
Expected: PASS (incluidas las specs de mailers existentes).

- [ ] **Step 7: Commit**

```bash
git add db/migrate/20261206010000_create_email_logs.rb db/schema.rb app/models/email_log.rb app/mailers config/application.rb app/models/sale_order.rb spec/mailers/email_logging_spec.rb spec/models/email_log_spec.rb
git commit -m "feat(correos): bitácora de correos enviados con estado y pedido"
```

---

### Task 2: Admin › Correos enviados

**Files:**
- Create: `app/controllers/admin/email_logs_controller.rb`
- Create: `app/views/admin/email_logs/index.html.erb`, `show.html.erb`, `_table.html.erb`, `_status_badge.html.erb`
- Modify: `config/routes.rb` (dentro de `namespace :admin`, junto a `whatsapp_requests`)
- Modify: `app/views/admin/partials/_sidebar.html.erb:60-63` (nuevo `<li>` después de "Pedidos WhatsApp")
- Test: `spec/requests/admin/email_logs_spec.rb`

**Interfaces:**
- Consumes: `EmailLog.recent`, `.search`, `.with_display_status`, `#label`, `#display_status`, `#body_stored?` (Task 1).
- Produces: rutas `admin_email_logs_path`, `admin_email_log_path(log)`; parcial `admin/email_logs/table` con local `email_logs:` y `show_order: true|false`; parcial `admin/email_logs/status_badge` con local `email_log:` (Enviado = success, No enviado = danger, Enviando = secondary).

- [ ] **Step 1: Write the failing tests**

```ruby
RSpec.describe 'Admin correos enviados', type: :request do
  let(:admin) { create(:user, :admin) }
  let(:order) { create(:sale_order) }
  let!(:sent) { EmailLog.create!(to: 'ana@example.com', subject: 'Recibimos tu pago - Pedido', mailer: 'OrderConfirmationMailer', mailer_action: 'payment_confirmation', sale_order: order, status: 'sent', sent_at: Time.current, html_body: '<p>Hola Ana</p><script>alert(1)</script>') }
  let!(:stale) { EmailLog.create!(to: 'luis@example.com', subject: 'Confirmación', mailer: 'OrderConfirmationMailer', mailer_action: 'order_confirmation', status: 'sending', created_at: 20.minutes.ago) }

  before { sign_in admin }

  it 'lista los correos con estado y enlace al pedido' do
    get admin_email_logs_path
    expect(response.body).to include('Correos enviados', 'ana@example.com', 'Enviado', 'No enviado', admin_sale_order_path(order))
  end

  it 'filtra por estado y busca por correo o pedido' do
    get admin_email_logs_path(status: 'failed')
    expect(response.body).to include('luis@example.com')
    expect(response.body).not_to include('ana@example.com')
    get admin_email_logs_path(q: order.id)
    expect(response.body).to include('ana@example.com')
    expect(response.body).not_to include('luis@example.com')
  end

  it 'aísla el html en un iframe sandbox' do
    get admin_email_log_path(sent)
    expect(response.body).to match(/<iframe[^>]*sandbox=""/)
    expect(response.body).not_to include('<script>alert(1)</script>')
  end

  it 'avisa cuando el contenido no se guardó' do
    devise = EmailLog.create!(to: 'ana@example.com', subject: 'Reset', mailer: 'Devise::Mailer', mailer_action: 'reset_password_instructions', status: 'sent')
    get admin_email_log_path(devise)
    expect(response.body).to include('Contenido no guardado por seguridad')
  end

  it 'no deja entrar a un cliente' do
    sign_in create(:user)
    get admin_email_logs_path
    expect(response).to redirect_to(root_path)
  end
end
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `~/.rvm/bin/rvm 3.2.3 do bundle exec rspec spec/requests/admin/email_logs_spec.rb`
Expected: FAIL con `undefined local variable or method 'admin_email_logs_path'`.

- [ ] **Step 3: Implementar controlador, rutas, vistas y menú**

`Admin::EmailLogsController < ApplicationController` con `before_action :authenticate_user!` y `:authorize_admin!` (como `Admin::WhatsappRequestsController`); `index` → `EmailLog.recent.includes(:sale_order)`, filtros `params[:status]` y `params[:q]`, `.page(params[:page]).per(25)`; `show` → `EmailLog.find`. Rutas `resources :email_logs, only: %i[index show]`. Vista `show`: metadatos y, si `body_stored?` y hay `html_body`, `<iframe sandbox="" srcdoc="<%= @email_log.html_body %>">` (ERB escapa el atributo; altura fija ~600px, ancho 100%); si no hay html pero sí texto, `<pre>`; si no `body_stored?`, "Contenido no guardado por seguridad". Columnas de la tabla: Fecha (`%d/%m/%Y %H:%M`), Para, Asunto (enlace a show), Tipo (`label`), Pedido (enlace si hay, omitida con `show_order: false`), Estado (badge). Sidebar: `admin_sidebar_link 'Correos enviados', admin_email_logs_path, icon: 'envelope'`. `paginate` al pie, filtros como en `whatsapp_requests/index`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `~/.rvm/bin/rvm 3.2.3 do bundle exec rspec spec/requests/admin/email_logs_spec.rb spec/requests/admin/admin_anonymous_access_spec.rb`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add app/controllers/admin/email_logs_controller.rb app/views/admin/email_logs config/routes.rb app/views/admin/partials/_sidebar.html.erb spec/requests/admin/email_logs_spec.rb
git commit -m "feat(admin): página de correos enviados"
```

---

### Task 3: Sección "Correos" en la ficha del pedido

**Files:**
- Modify: `app/views/admin/sale_orders/show.html.erb` (nueva tarjeta después del bloque `shipment_button`, antes de "Notas")
- Test: `spec/requests/admin/sale_order_email_logs_spec.rb`

**Interfaces:**
- Consumes: `SaleOrder#email_logs` (Task 1), parcial `admin/email_logs/table` con `show_order: false` (Task 2).

- [ ] **Step 1: Write the failing test**

```ruby
RSpec.describe 'Correos en la ficha del pedido', type: :request do
  before { sign_in create(:user, :admin) }

  it 'muestra solo los correos del pedido' do
    order = create(:sale_order)
    other = create(:sale_order)
    EmailLog.create!(to: 'ana@example.com', subject: 'Recibimos tu pago A', mailer: 'OrderConfirmationMailer', mailer_action: 'payment_confirmation', sale_order: order, status: 'sent')
    EmailLog.create!(to: 'otro@example.com', subject: 'Recibimos tu pago B', mailer: 'OrderConfirmationMailer', mailer_action: 'payment_confirmation', sale_order: other, status: 'sent')
    get admin_sale_order_path(order)
    expect(response.body).to include('Correos', 'Recibimos tu pago A')
    expect(response.body).not_to include('Recibimos tu pago B')
  end

  it 'dice cuando no hay correos' do
    get admin_sale_order_path(create(:sale_order))
    expect(response.body).to include('No se han enviado correos de este pedido')
  end
end
```

- [ ] **Step 2: Run test to verify it fails**

Run: `~/.rvm/bin/rvm 3.2.3 do bundle exec rspec spec/requests/admin/sale_order_email_logs_spec.rb`
Expected: FAIL (texto no encontrado).

- [ ] **Step 3: Implementar la tarjeta**

Tarjeta con el mismo markup que "Notas" (`card border-0 shadow-sm mb-4`, encabezado `<i class="fa-solid fa-envelope">` + "Correos"); cuerpo: `render 'admin/email_logs/table', email_logs: @sale_order.email_logs.recent, show_order: false`, o el texto vacío.

- [ ] **Step 4: Run test to verify it passes**

Run: `~/.rvm/bin/rvm 3.2.3 do bundle exec rspec spec/requests/admin/sale_order_email_logs_spec.rb`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add app/views/admin/sale_orders/show.html.erb spec/requests/admin/sale_order_email_logs_spec.rb
git commit -m "feat(admin): correos del pedido en su ficha"
```

---

### Task 4: Días de envío en "Recibimos tu pago"

**Files:**
- Create: `app/models/shipping_schedule.rb`
- Modify: `app/views/order_confirmation_mailer/payment_confirmation.html.erb`, `payment_confirmation.text.erb`
- Test: `spec/models/shipping_schedule_spec.rb`, `spec/mailers/payment_confirmation_shipping_days_spec.rb`

**Interfaces:**
- Consumes: `SaleOrder#order_shipping_address` (`shipping_method` código, `shipping_method_name`), `SaleOrder::PICKUP_SHIPPING_CODES`.
- Produces: `ShippingSchedule.notices_for(sale_order) -> Array<String>` con las constantes `ShippingSchedule::SEPOMEX_NOTICE`, `FEDEX_DHL_NOTICE`, `PICKUP_NOTICE` (textos exactos de Global Constraints).

- [ ] **Step 1: Write the failing tests**

`spec/models/shipping_schedule_spec.rb` (helper: `order_with(code, name)` crea `sale_order` + `order_shipping_address` con `shipping_method: code, raw_address_json: { 'shipping_method_name' => name }`):
- `('correos', 'CORREOS DE MÉXICO')` → `[SEPOMEX_NOTICE]`
- `('sepomex', nil)` → `[SEPOMEX_NOTICE]` (el nombre cae a `humanize` del código)
- `('fedex', 'Fedex Express')` → `[FEDEX_DHL_NOTICE]`
- `('dhl', 'DHL')` → `[FEDEX_DHL_NOTICE]`
- `('recoger_tienda', 'Recoger en tienda')` → `[PICKUP_NOTICE]`
- `('estafeta', 'Estafeta')` → `[SEPOMEX_NOTICE, FEDEX_DHL_NOTICE]`
- pedido sin `order_shipping_address` → `[SEPOMEX_NOTICE, FEDEX_DHL_NOTICE]`

`spec/mailers/payment_confirmation_shipping_days_spec.rb`:
- Pedido con Correos → `mail.html_part.decoded` y `mail.text_part.decoded` incluyen `'salen los sábados'` y no `'jueves'`.
- Ambas partes **no** incluyen `'Te notificaremos cuando tu pedido sea enviado'`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `~/.rvm/bin/rvm 3.2.3 do bundle exec rspec spec/models/shipping_schedule_spec.rb spec/mailers/payment_confirmation_shipping_days_spec.rb`
Expected: FAIL con `uninitialized constant ShippingSchedule`.

- [ ] **Step 3: Implementar `ShippingSchedule` y plantillas**

Regla: pickup si `shipping_method` ∈ `SaleOrder::PICKUP_SHIPPING_CODES`; si no, comparar `"#{shipping_method} #{shipping_method_name}"` en minúsculas y sin acentos (`I18n.transliterate`) contra `/correos|sepomex|mexpost/` y `/fedex|dhl/`; sin coincidencias o sin snapshot → ambas. En las plantillas, quitar la frase de "Te notificaremos…" y listar `ShippingSchedule.notices_for(@sale_order)` (HTML: un `<p>` por aviso, con el día en `<strong>`; texto: una línea por aviso).

- [ ] **Step 4: Run tests to verify they pass**

Run: `~/.rvm/bin/rvm 3.2.3 do bundle exec rspec spec/models/shipping_schedule_spec.rb spec/mailers`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add app/models/shipping_schedule.rb app/views/order_confirmation_mailer/payment_confirmation.* spec/models/shipping_schedule_spec.rb spec/mailers/payment_confirmation_shipping_days_spec.rb
git commit -m "feat(correos): días de envío en 'Recibimos tu pago'"
```

---

### Task 5: Correo "Tu pedido va en camino" con número de guía

**Files:**
- Create: `app/models/tracking_link.rb`
- Create: `app/views/order_confirmation_mailer/shipment_tracking.html.erb`, `shipment_tracking.text.erb`
- Modify: `app/mailers/order_confirmation_mailer.rb` (acción nueva)
- Modify: `app/models/shipment.rb` (callback)
- Modify: `app/models/email_log.rb` (`LABELS['OrderConfirmationMailer#shipment_tracking'] = 'Guía de envío'`)
- Test: `spec/models/tracking_link_spec.rb`, `spec/models/shipment_tracking_email_spec.rb`, `spec/mailers/shipment_tracking_mailer_spec.rb`

**Interfaces:**
- Consumes: `SaleOrder has_one :shipment`; `Shipment#delivery_personal?`; registro automático en bitácora (Task 1: el mailer debe asignar `@sale_order`).
- Produces:
  - `TrackingLink.for(carrier, number) -> TrackingLink::Result` con `url: String|nil`, `direct: Boolean` (true = la URL ya abre esa guía).
    - `/fedex/i` → `"https://www.fedex.com/fedextrack/?trknbr=#{CGI.escape(number)}"`, direct
    - `/dhl/i` → `"https://www.dhl.com/mx-es/home/rastreo.html?tracking-id=#{CGI.escape(number)}"`, direct
    - `/correos|sepomex|mexpost/i` (sin acentos) → `"https://www.correosdemexico.gob.mx/SSLServicios/SeguimientoEnvio/Seguimiento.aspx"`, no direct
    - otro → `url: nil`
  - `OrderConfirmationMailer#shipment_tracking(sale_order, corrected: false)`; asuntos exactos: `"Tu pedido ##{id} va en camino - Pasatiempos"` / `"Actualizamos la guía de tu pedido ##{id} - Pasatiempos"`.

- [ ] **Step 1: Write the failing tests**

`spec/models/tracking_link_spec.rb`: un caso por regla de arriba, incluido `('Correos de México', 'MX123')` → url de Correos, `direct: false`; `('Estafeta', 'X')` → `url: nil`; guía con espacio se escapa.

`spec/models/shipment_tracking_email_spec.rb` (pedido de tienda = `create(:sale_order, idempotency_key: SecureRandom.hex(8))`, shipment `courier` sin guía):
```ruby
it 'avisa al cliente cuando se captura la guía' do
  expect { shipment.update!(tracking_number: '123456789012') }
    .to have_enqueued_mail(OrderConfirmationMailer, :shipment_tracking).with(order, corrected: false).once
end

it 'reenvía con la guía corregida' do
  shipment.update!(tracking_number: '111')
  expect { shipment.update!(tracking_number: '222') }
    .to have_enqueued_mail(OrderConfirmationMailer, :shipment_tracking).with(order, corrected: true).once
end
```
Y casos `not_to have_enqueued_mail(OrderConfirmationMailer, :shipment_tracking)`: guía igual con espacios (`' 111 '` tras `'111'`); guía borrada (`nil`); otro campo cambia (`estimated_delivery`); pedido sin `idempotency_key`; `delivery_type: :personal`. Más: crear el shipment ya con guía en un pedido de tienda **sí** encola (`corrected: false`).

`spec/mailers/shipment_tracking_mailer_spec.rb`: con carrier `FedEx` y guía `123456789012`, html y texto incluyen la guía, `'FedEx'` y `https://www.fedex.com/fedextrack/?trknbr=123456789012`; con `corrected: true` el asunto es el de corrección; con `Correos de México` incluye la URL de Correos y `'copia tu número de guía'`; con `Estafeta` no hay `Rastrear mi pedido`; se crea un `EmailLog` con `mailer_action: 'shipment_tracking'` y `sale_order_id` del pedido.

- [ ] **Step 2: Run tests to verify they fail**

Run: `~/.rvm/bin/rvm 3.2.3 do bundle exec rspec spec/models/tracking_link_spec.rb spec/models/shipment_tracking_email_spec.rb spec/mailers/shipment_tracking_mailer_spec.rb`
Expected: FAIL con `uninitialized constant TrackingLink`.

- [ ] **Step 3: Implementar**

- `TrackingLink` (PORO con `Result = Data.define(:url, :direct)`), coincidencia sobre `I18n.transliterate(carrier.to_s).downcase`.
- `Shipment`: `after_commit :enqueue_tracking_email, on: %i[create update], if: :tracking_email_due?`. `tracking_email_due?`: `saved_change_to_tracking_number?`, el valor nuevo con `strip` presente y distinto del anterior con `strip`, `!delivery_personal?`, `sale_order&.idempotency_key.present?`. `corrected` = el anterior con `strip` estaba presente. Encolar `OrderConfirmationMailer.shipment_tracking(sale_order, corrected:).deliver_later` con `rescue StandardError` + log (mismo patrón que `SaleOrder#enqueue_payment_confirmation`).
- Mailer: asigna `@sale_order`, `@user`, `@shipment = sale_order.shipment`, `@tracking = TrackingLink.for(@shipment.carrier, @shipment.tracking_number.strip)`; `mail to: @user.email, subject: …`.
- Plantillas con el estilo de `payment_confirmation` (`order-email-container`, header, footer). Contenido: "Tu pedido #N va en camino" (o "Actualizamos la guía de tu pedido #N" + "La guía anterior tenía un error; usa esta."), paquetería, guía en `<strong>`; si `@tracking.url`: botón "Rastrear mi pedido"; si `!@tracking.direct`: "En la página de la paquetería, copia tu número de guía para rastrearlo." Texto plano equivalente con la URL en línea aparte.

- [ ] **Step 4: Run tests to verify they pass**

Run: `~/.rvm/bin/rvm 3.2.3 do bundle exec rspec spec/models/tracking_link_spec.rb spec/models/shipment_tracking_email_spec.rb spec/mailers spec/models/sale_order_preparing_flow_spec.rb`
Expected: PASS (el flujo de preparación existente sigue verde).

- [ ] **Step 5: Verificar enlaces de rastreo**

`curl -sL -o /dev/null -w "%{http_code}"` a la URL de FedEx y de Correos → `200`. DHL bloquea curl: anotarlo para que la dueña lo pruebe en navegador tras el deploy.

- [ ] **Step 6: Commit**

```bash
git add app/models/tracking_link.rb app/models/shipment.rb app/models/email_log.rb app/mailers/order_confirmation_mailer.rb app/views/order_confirmation_mailer/shipment_tracking.* spec/models/tracking_link_spec.rb spec/models/shipment_tracking_email_spec.rb spec/mailers/shipment_tracking_mailer_spec.rb
git commit -m "feat(correos): avisar al cliente su número de guía y reenviar si se corrige"
```

---

### Task 6: Remitente de `PreorderMailer`

**Files:**
- Modify: `app/mailers/preorder_mailer.rb:4` (borrar `default from: 'notificaciones@tienda.test'`)
- Test: `spec/mailers/preorder_mailer_spec.rb`

- [ ] **Step 1: Write the failing test** — `PreorderMailer.assigned(reservation.id).from` `eq(['soporte@pasatiempos.com.mx'])` (crear `preorder_reservation` con su factory).
- [ ] **Step 2: Run** `~/.rvm/bin/rvm 3.2.3 do bundle exec rspec spec/mailers/preorder_mailer_spec.rb` → FAIL (`["notificaciones@tienda.test"]`).
- [ ] **Step 3: Borrar la línea.**
- [ ] **Step 4: Run** el mismo comando → PASS.
- [ ] **Step 5: Commit** `git commit -m "fix(correos): preventa sale desde soporte@pasatiempos.com.mx"`

---

### Task 7: Verificación final

- [ ] **Step 1:** `~/.rvm/bin/rvm 3.2.3 do bundle exec rubocop app config` → sin ofensas nuevas.
- [ ] **Step 2:** Suite completa sin tocar nada mientras corre: `~/.rvm/bin/rvm 3.2.3 do bundle exec rspec` → 0 fallos (system specs con `RUN_SYSTEM_SPECS=1` si se tocó UI con JS; aquí no hay JS nuevo).
- [ ] **Step 3:** `graphify update .`
- [ ] **Step 4:** Commit de cualquier ajuste; push y PR contra `main`.
