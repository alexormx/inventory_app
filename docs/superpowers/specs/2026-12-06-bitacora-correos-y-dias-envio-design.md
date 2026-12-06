# Bitácora de correos enviados + días de envío en "Recibimos tu pago"

Fecha: 2026-12-06 · Rama: `feat/bitacora-correos`

## Intención

Hoy la dueña de la tienda no tiene forma de saber qué correos salieron de la
app, a quién, ni con qué contenido. Quiere poder verlos **dentro de la app**,
ligados al pedido, para atender a clientes ("¿te llegó la confirmación?").

Además, al recibir el pago de un pedido en línea, el cliente debe saber que su
pedido está en preparación y **qué día sale**: Correos de México (Sepomex) los
**sábados**, FedEx/DHL los **jueves**.

## Metas

1. Registrar todo correo que la app intenta enviar (clientes y avisos al
   admin, incluidos los de Devise), con estado Enviando / Enviado / No enviado.
2. Página Admin › Correos enviados: lista + detalle que muestra el correo tal
   como lo recibió el destinatario.
3. Sección "Correos" en la ficha del pedido (admin) con los correos de ese
   pedido.
4. Correo "Recibimos tu pago" con el aviso del día de envío según la paquetería
   elegida.
5. Correo con número de guía y enlace de rastreo al capturarla o corregirla.
6. Corregir el remitente de `PreorderMailer` (`notificaciones@tienda.test`,
   dominio inexistente) para que herede `soporte@pasatiempos.com.mx`.

## No metas

- Saber si el correo se abrió o rebotó después de que Brevo lo aceptó (eso
  sigue en el panel de Brevo › Transaccional › Logs).
- Copia BCC a un buzón (descartado: ver Enfoques).
- Reenviar correos desde la bitácora.
- Limpieza automática de registros viejos (volumen bajo; se agrega si crece).
- Correo de "pedido enviado" sin guía (p. ej. Sepomex antes de tener número);
  el aviso sale cuando se captura la guía.
- Mostrar la guía en la cuenta del cliente (posible siguiente paso).

## Anti-metas (sería un fracaso aunque funcione)

- Guardar el contenido de correos de Devise (restablecer contraseña,
  confirmación, desbloqueo): llevan enlaces que dan acceso a la cuenta.
- Que un error al escribir la bitácora impida o retrase el envío del correo.
- Que la bitácora muestre `product_sku` / `supplier_product_code` en algún
  lugar visible al cliente (la bitácora es solo admin; los correos no cambian
  de contenido salvo el punto 4).
- Exponer HTML del correo sin aislar dentro del admin (puede traer contenido
  escrito por clientes).

## Enfoques considerados

| Enfoque | A favor | En contra |
|---|---|---|
| A. BCC a un buzón | 1 línea | Llena el buzón, no ligado al pedido, cada correo cuenta doble en la cuota de Brevo, filtraría enlaces de contraseña |
| **B. Bitácora en la app (elegido)** | Ligado al pedido, visible en el admin, también registra fallos | Tabla nueva + 2 pantallas; no sabe de aperturas/rebotes |
| C. Panel de Brevo | Cero código, ve entregas/aperturas/rebotes | Fuera de la app, no ligado al pedido |

La dueña eligió **B** (2026-12-06). C queda como complemento para rebotes.

## Diseño

### Registro (un solo punto de enganche)

- `ApplicationMailer` (del que heredan todos, incluido Devise vía
  `config.parent_mailer`) marca cada mensaje con su origen
  (`Clase#acción`) y, cuando aplica, el pedido relacionado, usando
  cabeceras internas.
- Un **interceptor** de ActionMailer crea el registro en estado `sending`
  justo antes de entregar y **retira las cabeceras internas** para que no
  lleguen al destinatario.
- Un **observer** lo pasa a `sent` (con `sent_at`) cuando el SMTP lo acepta.
  Si la entrega lanza excepción, el registro se queda en `sending`, que la UI
  muestra como **"No enviado"** pasados unos minutos (o se marca `failed` si
  el builder encuentra un enganche limpio para el error).
- Toda escritura a la bitácora va en `rescue` + log: nunca bloquea el envío.
- Reintentos de `deliver_later`: evitar duplicados correlacionando por
  `Message-ID` (asignarlo en el mailer si aún no existe). Si no es limpio, un
  duplicado por reintento es aceptable.

### Datos (tabla `email_logs`, nombre a criterio del builder)

- destinatarios (to, cc, bcc), remitente, asunto
- `mailer` + `action` (p. ej. `OrderConfirmationMailer#payment_confirmation`)
  y una etiqueta legible en español para la UI
- `sale_order_id` opcional (FK, `on_delete: nullify`) — los pedidos en blanco
  se borran con `SaleOrders::DestroyBlankOrder`; la bitácora no debe impedirlo
- `user_id` opcional si se puede inferir del destinatario (a criterio)
- `html_body` / `text_body` — **nulos para correos de Devise**
- `status` (`sending` / `sent` / `failed`), `sent_at`, `message_id`
- Índices: `created_at`, `sale_order_id`, `status`

Ligar al pedido: `order_confirmation`, `mercado_pago_ticket`,
`payment_confirmation`. Los demás (preventa, WhatsApp, Devise) sin pedido.

### Admin › Correos enviados

- Entrada en el menú lateral del admin.
- Lista paginada, más recientes primero; columnas: fecha, para, asunto,
  pedido (enlace), estado (badge). Filtro por estado; búsqueda por correo o
  número de pedido.
- Detalle: metadatos + el HTML renderizado en un `<iframe sandbox srcdoc>`
  (sin scripts). Para Devise: "Contenido no guardado por seguridad".
- Solo admins (mismo control que el resto de `Admin::`).

### Ficha del pedido (admin `sale_orders/show`)

Sección "Correos" con la misma tabla filtrada por `sale_order_id`; vacía:
"No se han enviado correos de este pedido".

### Correo "Recibimos tu pago" (`payment_confirmation`, html + text)

El disparador no cambia (Pending → Confirmed, pedido de la tienda, saldado).
Contenido nuevo según `requested_shipping_method_name` /
`order_shipping_address.shipping_method`:

- Nombre contiene `correos` o `sepomex` o `mexpost` (sin importar mayúsculas):
  "Los envíos por Correos de México salen los **sábados**."
- Contiene `fedex` o `dhl`: "Los envíos por FedEx y DHL salen los **jueves**."
- Código `recoger_tienda` (`SaleOrder::PICKUP_SHIPPING_CODES`): sin días de
  envío; "Te contactaremos para coordinar cuándo puedes pasar por él."
  *(llamada del agente, a confirmar por la dueña)*
- Cualquier otro / sin snapshot: mostrar ambas líneas.
- Se quita "Te notificaremos cuando tu pedido sea enviado" (no existe tal
  correo). *(llamada del agente)*

Las reglas viven en un solo lugar (helper o método del modelo), fijas en
código; cambiar un día es un cambio de una línea.

### Correo "Tu pedido va en camino" (número de guía) — agregado 2026-12-06

Para que el cliente pueda rastrear su paquete. Hoy no ve la guía en ningún
lado (ni en su cuenta ni por correo).

- **Cuándo:** al hacer commit de un `Shipment` cuyo `tracking_number` cambió y
  quedó con valor (comparando sin espacios):
  - de vacío a con valor → "Tu pedido #N va en camino - Pasatiempos"
  - de un valor a otro distinto (corrección) → "Actualizamos la guía de tu
    pedido #N - Pasatiempos". **Decisión de la dueña: sí se reenvía.**
  - Aplica a despachar desde Preparación y a editar el envío después.
- **Solo pedidos de la tienda** (`sale_order.idempotency_key` presente), igual
  que "Recibimos tu pago": la importación por API usa la guía de relleno
  `A00000000MX` en históricos y no debe escribirle a nadie.
- **No aplica** a entregas personales (`delivery_personal?` / recoger en tienda).
- **Contenido:** paquetería, número de guía y botón "Rastrear mi pedido":
  - FedEx → `https://www.fedex.com/fedextrack/?trknbr=<guía>` (abre la guía)
  - DHL → `https://www.dhl.com/mx-es/home/rastreo.html?tracking-id=<guía>`
    (abre la guía; el sitio bloquea curl, verificar en navegador)
  - Correos de México / Sepomex →
    `https://www.correosdemexico.gob.mx/SSLServicios/SeguimientoEnvio/Seguimiento.aspx`
    (no acepta la guía por URL: el correo pide copiar el número)
  - Otra paquetería → solo el número, sin botón.
- Queda en la bitácora, ligado al pedido.

## Restricciones del proyecto

- Prod en dyno Basic de 512 MB; Solid Queue en dyno worker aparte. Los
  correos salen desde el worker: el interceptor/observer corren ahí.
- Migración corre en la fase `release:` de Heroku.
- `custom_attributes` y demás no se tocan.
- Specs: request/model specs para registro y filtros; spec del contenido del
  correo por paquetería; un spec de que Devise no guarda cuerpo.

## Queda a criterio del builder

Nombres de tabla/clases, paginación existente en el admin, forma exacta de
las cabeceras internas, ubicación del helper de días de envío, y estilo de
la tabla (seguir el de otras listas del admin).
