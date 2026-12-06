function createElementWithClasses(tag, classes = [], options = {}) {
  const el = document.createElement(tag);
  el.classList.add(...classes);
  if (options.text) el.textContent = options.text;
  if (options.src) el.src = options.src;
  if (options.alt) el.alt = options.alt;
  if (options.html) el.innerHTML = options.html;
  return el;
}

function buildProductSearchItem(product) {
  const item = createElementWithClasses("button", ["list-group-item", "list-group-item-action"]);
  const container = createElementWithClasses("div", ["d-flex", "align-items-center"]);

  const img = createElementWithClasses("img", ["me-2", "rounded", "product-order-image"], {
    src: product.thumbnail_url,
    alt: product.product_name
  });

  const textContainer = document.createElement("div");
  textContainer.appendChild(createElementWithClasses("strong", [], { text: product.product_name }));
  textContainer.appendChild(createElementWithClasses("small", ["text-muted", "d-block"], {
    text: `SKU: ${product.product_sku}`
  }));

  container.append(img, textContainer);
  item.appendChild(container);
  item.dataset.product = JSON.stringify(product);
  return item;
}

let addProductToCurrentSaleOrder = null;

function handleSaleOrderProductSelection(event) {
  if (!event.detail || !addProductToCurrentSaleOrder) return;

  addProductToCurrentSaleOrder(event.detail);
}

function clearSaleOrderProductSelection() {
  addProductToCurrentSaleOrder = null;
}

function initializeSaleOrderProductSelection() {
  clearSaleOrderProductSelection();

  const resultsBox = document.querySelector("#product-search-results");
  const tbody = document.querySelector("#order-items-table tbody");
  const contextElement = document.querySelector(".order-context");
  const context = contextElement?.dataset?.context || "default";
  let index = tbody?.children.length || 0;

  // Solo aplicar este manejador en el contexto de ventas para evitar choques con POs
  if (!resultsBox || !tbody || context !== "sale-order") return;

  addProductToCurrentSaleOrder = (product) => {
    const row = buildBlankPurchaseOrderItemRow(index);

    // Fill in product details
    row.querySelector(".item-product-id").value = product.id;
    row.querySelector(".item-product-name").textContent = product.product_name;
    row.querySelector(".item-qty").value = 1;
    // Precio de venta actual del catálogo (Product#selling_price) como precio unitario.
    row.querySelector(".item-unit-cost").value = product.selling_price ?? 0;

    applyDefaultCondition(row, product);

    // Fill stock info (for sale orders)
    const stockCell = row.querySelector(".item-stock-cell");
    if (stockCell && product.stock_available !== undefined) {
      const availableClass = product.stock_available > 0 ? 'success' : 'danger';
      let stockHtml = `<span class="badge bg-${availableClass}" title="Disponible">${product.stock_available}</span>`;
      if (product.stock_reserved > 0) {
        stockHtml += ` <span class="badge bg-warning text-dark" title="Apartado">${product.stock_reserved}</span>`;
      }
      if (product.stock_in_transit > 0) {
        stockHtml += ` <span class="badge bg-info" title="En tránsito">${product.stock_in_transit}</span>`;
      }
      stockCell.innerHTML = stockHtml;
    }

    // Fill volume and weight fields
    const volume = (product.length_cm || 0) * (product.width_cm || 0) * (product.height_cm || 0);

    const volumeField = row.querySelector(".item-volume");
    if (volumeField) {
      volumeField.value = volume;
      volumeField.dataset.unitVolume = volume;
    }

    const weightField = row.querySelector(".item-weight");
    if (weightField) {
      weightField.value = product.weight_gr || 0;
      weightField.dataset.unitWeight = product.weight_gr || 0;
    }

    // ✅ Remove placeholder row
    const placeholderRow = document.querySelector(".order-without-items");
    if (placeholderRow) placeholderRow.remove();

    tbody.appendChild(row);
    index++;

    // Clear search UI
    const si = document.querySelector("#product-search");
    if (si) si.value = "";
    resultsBox.innerHTML = "";

    // Trigger update of totals
    updateItemTotals();
  };
}

// Register the document-level selection handlers once. Each Turbo load only
// replaces the callback that targets the current sale-order DOM.
document.addEventListener("product:selected", handleSaleOrderProductSelection);
document.addEventListener("product-search:selected", handleSaleOrderProductSelection);
document.addEventListener("turbo:load", initializeSaleOrderProductSelection);
document.addEventListener("turbo:before-cache", clearSaleOrderProductSelection);

function buildBlankPurchaseOrderItemRow(index) {
  const tr = createElementWithClasses("tr", ["item-row"]);
  const contextElement = document.querySelector(".order-context");
  if (!contextElement) console.warn("⚠️ .order-context not found in DOM");
  const context = contextElement?.dataset?.context || "default";
  const contextText = context === "purchase-order" ? "purchase" : "sale";

  // --- Product ID and name ---
  const productCell = document.createElement("td");
  const hiddenInput = createElementWithClasses("input", ["item-product-id"]);
  hiddenInput.type = "hidden";
  hiddenInput.name = `${contextText}_order[${contextText}_order_items_attributes][${index}][product_id]`;

  const productName = createElementWithClasses("span", ["item-product-name", "text-muted", "small"], { text: "—" });

  productCell.append(hiddenInput, productName);
  if (context === "sale-order") productCell.appendChild(buildConditionSelect(index));
  tr.appendChild(productCell);

  // --- Stock info (only for sale orders) ---
  if (context === "sale-order") {
    const stockCell = document.createElement("td");
    stockCell.className = "text-center item-stock-cell";
    stockCell.innerHTML = '<span class="text-muted">—</span>';
    tr.appendChild(stockCell);
  }

  // TODO: Need to fix the sales order save
  // --- Quantity ---
  tr.appendChild(buildInputTd("quantity", index, context, {
    classes: ["form-control", "form-control-sm", "item-qty"],
    type: "number", step: 1, value: 1, min: 1
  }));

  // --- Unit Cost ---
  tr.appendChild(buildInputTd("unit_cost", index, context, {
    classes: ["form-control", "form-control-sm", "item-unit-cost"],
    type: "number", step: 0.01
  }));
  if (context === "sale-order") {
    // --- Unit Discount --- (por defecto 0)
    tr.appendChild(buildInputTd("unit_discount", index, context, {
      classes: ["form-control", "form-control-sm", "item-unit-discount"],
      type: "number", step: 0.01, value: 0
    }));

    // --- Unit final Price ---
    tr.appendChild(buildInputTd("unit_final_price", index, context, {
      classes: ["form-control", "form-control-sm", "item-unit-final-price", "form-control-plaintext"],
      type: "number", step: 0.01, readonly: true
    }));

        // --- Line Volume ---
    tr.appendChild(buildInputTd("total_line_volume", index, context, {
      classes: ["form-control-plaintext", "form-control-sm", "item-volume"],
      type: "text", readonly: true
    }));

    // --- Line Weight ---
    tr.appendChild(buildInputTd("total_line_weight", index, context, {
      classes: ["form-control-plaintext", "form-control-sm", "item-weight"],
      type: "text", readonly: true
    }));

    // --- Total Line Cost ---
    tr.appendChild(buildInputTd("total_line_cost", index, context, {
      classes: ["form-control-plaintext", "form-control-sm", "item-total-line-cost"],
      type: "text", readonly: true
    }));
  }



  if (context === "purchase-order") {
        // --- Line Volume ---
    tr.appendChild(buildInputTd("total_line_volume", index, context, {
      classes: ["form-control-plaintext", "form-control-sm", "item-volume"],
      type: "text", readonly: true
    }));

    // --- Line Weight ---
    tr.appendChild(buildInputTd("total_line_weight", index, context, {
      classes: ["form-control-plaintext", "form-control-sm", "item-weight"],
      type: "text", readonly: true
    }));

    // --- Unit Additional Cost ---
    tr.appendChild(buildInputTd("unit_additional_cost", index, context, {
      classes: ["form-control-plaintext", "form-control-sm", "item-unit-additional-cost"],
      type: "number", readonly: true
    }));

    // --- Unit Compose Cost ---
    tr.appendChild(buildInputTd("unit_compose_cost", index, context, {
      classes: ["form-control-plaintext", "form-control-sm", "item-unit-compose-cost"],
      type: "text", readonly: true
    }));

    // --- Unit Compose Cost in MXN ---
    tr.appendChild(buildInputTd("unit_compose_cost_in_mxn", index, context, {
      classes: ["form-control-plaintext", "form-control-sm", "item-unit-compose-cost-mxn"],
      type: "text", readonly: true
    }));

    // --- Total Line Cost ---
    tr.appendChild(buildInputTd("total_line_cost", index, context, {
      classes: ["form-control-plaintext", "form-control-sm", "item-total-cost"],
      type: "text", readonly: true
    }));

      // --- Line Total Cost in MXN ---
    tr.appendChild(buildInputTd("total_line_cost_in_mxn", index, context, {
      classes: ["form-control-plaintext", "form-control-sm", "item-line-total-cost-mxn"],
      type: "text", readonly: true
    }));
  }



  // --- Remove Button ---
  const actionTd = document.createElement("td");
  const removeBtn = createElementWithClasses("button", ["btn", "btn-sm", "btn-outline-danger", "remove-item"]);
  removeBtn.type = "button";
  removeBtn.innerHTML = `<i class="fa-solid fa-trash"></i>`;
  actionTd.appendChild(removeBtn);
  tr.appendChild(actionTd);

  return tr;
}

// La condición decide qué piezas puede tomar la línea: una MIB no cubre una
// línea "Nuevo". Las opciones vienen del formulario (data-conditions) para no
// duplicar el catálogo de condiciones aquí.
function buildConditionSelect(index) {
  const select = createElementWithClasses("select", ["form-select", "form-select-sm", "mt-1", "item-condition"]);
  select.name = `sale_order[sale_order_items_attributes][${index}][item_condition]`;
  select.setAttribute("aria-label", "Condición");
  const source = document.querySelector("[data-item-conditions]");
  let conditions = [["brand_new", "Nuevo (Sellado)"]];
  try {
    if (source) conditions = JSON.parse(source.dataset.itemConditions);
  } catch (_e) { /* deja el valor por defecto */ }
  conditions.forEach(([value, label]) => {
    const option = document.createElement("option");
    option.value = value;
    option.textContent = label;
    select.appendChild(option);
  });
  return select;
}

// Preselecciona la condición que sí tiene piezas (p. ej. "Suelto" en un
// coleccionable) y muestra cuántas hay de cada una.
function applyDefaultCondition(row, product) {
  const select = row.querySelector(".item-condition");
  if (!select) return;
  const wanted = product.default_condition;
  if (wanted && Array.from(select.options).some((o) => o.value === wanted)) select.value = wanted;

  const counts = product.stock_by_condition || {};
  const labels = Object.fromEntries(Array.from(select.options).map((o) => [o.value, o.textContent]));
  const parts = Object.entries(counts)
    .filter(([, n]) => n > 0)
    .map(([cond, n]) => `${labels[cond] || cond}: ${n}`);
  if (parts.length === 0) return;
  const hint = createElementWithClasses("small", ["text-muted", "d-block", "item-condition-stock"], {
    text: `Libres — ${parts.join(", ")}`
  });
  select.insertAdjacentElement("afterend", hint);
}

function buildInputTd(field, index, context, options = {}) {
  const td = document.createElement("td");
  const input = document.createElement("input");
  const contextText = context === "purchase-order" ? "purchase" : "sale";
  if (field) {
    input.name = `${contextText}_order[${contextText}_order_items_attributes][${index}][${field}]`;
  }

  input.classList.add(...(options.classes || []));
  input.type = options.type || "text";
  if (options.step) input.step = options.step;
  if (options.value !== undefined) input.value = options.value;
  if (options.min !== undefined) input.min = options.min;
  if (options.readonly) input.readOnly = true;

  td.appendChild(input);
  return td;
}


// Calculate totals (subtotal, weight, volume, and extended line costs)
function updateItemTotals(fromTotals = false) {
  let subtotal = 0;
  let totalLinesVolume = 0;
  let totalLinesWeight = 0;
  const shippingCost = parseFloat(document.querySelector("#order_shipping_cost")?.value) || 0;
  const taxCost = parseFloat(document.querySelector("#order_tax_cost")?.value) || 0;
  const otherCost = parseFloat(document.querySelector("#order_other_cost")?.value) || 0;
  const exchangeRate = parseFloat(document.querySelector("#order_exchange_rate")?.value) || 1;
  const totalVolume = parseFloat(document.querySelector("#total_volume")?.value) || 0;


  // First, calculate total volume for all items to use for volume unit cost calculation
  document.querySelectorAll(".item-row").forEach(row => {
    const destroyInput = row.querySelector("input.item-destroy-flag");
    if (destroyInput?.value === "1") return;

    const qty = parseFloat(row.querySelector(".item-qty")?.value) || 0;
    const unitVolume = parseFloat(row.querySelector(".item-volume")?.dataset?.unitVolume) || 0;
    const unitWeight = parseFloat(row.querySelector(".item-weight")?.dataset?.unitWeight) || 0;

    totalLinesVolume += qty * unitVolume;
    totalLinesWeight += qty * unitWeight;
  });

  const totalAdditionalCost = shippingCost + taxCost + otherCost;

  // Get context
  const contextElement = document.querySelector(".order-context");
  const context = contextElement?.dataset?.context || "default";


  // Now calculate line totals and accumulate subtotal
  let itemCount = 0; // contador de líneas activas
  let totalQty = 0; // suma de todas las cantidades

  document.querySelectorAll(".item-row").forEach(row => {
    const destroyInput = row.querySelector("input.item-destroy-flag");
    if (destroyInput?.value === "1") return;

    itemCount++; // contar línea activa

    const qty = parseFloat(row.querySelector(".item-qty")?.value) || 0;
    const unitVolume = parseFloat(row.querySelector(".item-volume")?.dataset?.unitVolume) || 0;
    const unitWeight = parseFloat(row.querySelector(".item-weight")?.dataset?.unitWeight) || 0;
    const unitCost = parseFloat(row.querySelector(".item-unit-cost")?.value) || 0;

    totalQty += qty; // acumular cantidad total


    const lineVolume = qty * unitVolume;
    const volumeRate = totalLinesVolume > 0 ? (lineVolume / qty) / totalLinesVolume : 0;
    const unitAdditionalCost = totalAdditionalCost * volumeRate;
    const unitComposeCost = unitAdditionalCost + unitCost;
    const unitComposeCostMXN = unitComposeCost * exchangeRate;
    let lineTotal = qty * unitComposeCost;
    const lineTotalMXN = lineTotal * exchangeRate;

    if (context === "sale-order") {
      const unitDiscount = parseFloat(row.querySelector(".item-unit-discount")?.value) || 0;
      const unitFinalPrice = unitCost - unitDiscount;
      const unitFinalPriceField = row.querySelector(".item-unit-final-price");
      if (unitFinalPriceField) unitFinalPriceField.value = unitFinalPrice.toFixed(2);
      lineTotal = qty * unitFinalPrice;
      const totalLineCostField = row.querySelector(".item-total-line-cost");

      if (totalLineCostField) totalLineCostField.value = lineTotal.toFixed(2);

      subtotal += qty * unitFinalPrice;
    } else {
      const unitDiscount = parseFloat(row.querySelector(".item-unit-discount")?.value) || 0;
          // Update line fields
      const unitAdditionalCostField = row.querySelector(".item-unit-additional-cost");
      if (unitAdditionalCostField) unitAdditionalCostField.value = unitAdditionalCost.toFixed(2);
      const totalField = row.querySelector(".item-total-cost");
      if (totalField) totalField.value = lineTotal.toFixed(2);

      const lineTotalMxnField = row.querySelector(".item-line-total-cost-mxn");
      if (lineTotalMxnField) lineTotalMxnField.value = lineTotalMXN.toFixed(2);

      const unitComposeCostField = row.querySelector(".item-unit-compose-cost");
      if (unitComposeCostField) unitComposeCostField.value = unitComposeCost.toFixed(2);

      const unitComposeCostMxnField = row.querySelector(".item-unit-compose-cost-mxn");
      if (unitComposeCostMxnField) unitComposeCostMxnField.value = unitComposeCostMXN.toFixed(2);

      subtotal += qty * unitCost;
    }




  });

  // Update summary fields
  const subtotalField = document.querySelector("#order_subtotal") || document.querySelector("#sale_order_subtotal");
  if (subtotalField) subtotalField.value = subtotal.toFixed(2);

  // ✅ Actualizar displays visuales
  const displaySubtotal = document.getElementById("display-subtotal");
  if (displaySubtotal) displaySubtotal.textContent = `$${subtotal.toFixed(2)}`;

  const summarySubtotal = document.getElementById("summary-subtotal");
  if (summarySubtotal) summarySubtotal.textContent = `$${subtotal.toFixed(2)}`;

  // ✅ Actualizar contador de items y cantidad total en sidebar
  const summaryItemsCount = document.getElementById("summary-items-count");
  if (summaryItemsCount) summaryItemsCount.textContent = itemCount;

  const summaryTotalQty = document.getElementById("summary-total-qty");
  if (summaryTotalQty) summaryTotalQty.textContent = totalQty;

  const volumeField = document.querySelector("#total_volume");
  if (volumeField) volumeField.value = totalLinesVolume.toFixed(2);

  const weightField = document.querySelector("#total_weight");
  if (weightField) weightField.value = totalLinesWeight.toFixed(2);

  // ✅ Only call updateTotals if we are NOT already coming from updateTotals
  if (!fromTotals) {
    updateTotals();
  }

}

// ✅ Update a single row's total fields
function updateLineTotals(row) {
  const qty = parseFloat(row.querySelector(".item-qty")?.value) || 0;
  const unitCost = parseFloat(row.querySelector(".item-unit-cost")?.value) || 0;
  const volume = parseFloat(row.querySelector(".item-volume")?.dataset?.unitVolume) || 0;
  const weight = parseFloat(row.querySelector(".item-weight")?.dataset?.unitWeight) || 0;
  const unitDiscount = parseFloat(row.querySelector(".item-unit-discount")?.value) || 0;
  const unitFinalPrice = unitCost - unitDiscount;

  const totalCost = qty * unitCost;
  const totalVolume = qty * volume;
  const totalWeight = qty * weight;
  const totalLineCost = qty * unitFinalPrice;

  const unitFinalPriceField = row.querySelector(".item-unit-final-price");
  if (unitFinalPriceField) unitFinalPriceField.value = unitFinalPrice.toFixed(2);

  const totalLineCostField = row.querySelector(".item-total-line-cost");
  if (totalLineCostField) totalLineCostField.value = totalLineCost.toFixed(2);

  const totalField = row.querySelector(".item-total");
  if (totalField) totalField.value = totalCost.toFixed(2);

  const volumeField = row.querySelector(".item-volume");
  if (volumeField) volumeField.value = totalVolume.toFixed(2);

  const weightField = row.querySelector(".item-weight");
  if (weightField) weightField.value = totalWeight.toFixed(2);
}

// Event listeners for item quantity and unit cost changes
document.addEventListener("input", (e) => {
  if (e.target.matches(".item-qty, .item-unit-cost, .item-unit-discount")) {
    const row = e.target.closest(".item-row");
    if (row) {
      updateLineTotals(row);
      updateItemTotals();
    }
  }
});
// Event listener for remove button click
document.addEventListener("click", (e) => {
  if (e.target.matches(".remove-item, .remove-item *")) {
    const row = e.target.closest(".item-row");
    if (row) {
      removeItemRow(row);
    }
  }
});

// Update totals for the entire order
function updateTotals() {
  const contextElement = document.querySelector(".order-context");
  const context = contextElement?.dataset?.context || "default";

  const subtotal = parseFloat(document.querySelector("#sale_order_subtotal")?.value) || parseFloat(document.querySelector("#order_subtotal")?.value) || 0;
  let total = 0;

  if (context === "sale-order") {
    const taxRate = document.querySelector("#sale_order_tax_rate");
    const taxTotal = document.querySelector("#sale_order_total_tax");
    const discount = parseFloat(document.querySelector("#sale_order_discount")?.value) || 0;

    if (taxRate && taxTotal) {
      const taxRateValue = parseFloat(taxRate.value) || 0;
      const taxTotalValue = subtotal * (taxRateValue / 100);
      taxTotal.value = taxTotalValue.toFixed(2);

      total = subtotal + taxTotalValue - discount;

      const totalOrderValueInput = document.querySelector("#sale_order_total_order_value");
      if (totalOrderValueInput) totalOrderValueInput.value = total.toFixed(2);

      // ✅ Actualizar displays visuales en Sale Order
      const displayTotalTax = document.getElementById("display-total-tax");
      if (displayTotalTax) displayTotalTax.textContent = `$${taxTotalValue.toFixed(2)}`;

      const displayDiscount = document.getElementById("display-discount");
      if (displayDiscount) displayDiscount.textContent = `$${discount.toFixed(2)}`;

      const displayTotal = document.getElementById("display-total");
      if (displayTotal) displayTotal.textContent = `$${total.toFixed(2)}`;

      const summaryTotal = document.getElementById("summary-total");
      if (summaryTotal) summaryTotal.textContent = `$${total.toFixed(2)}`;

      const summaryTax = document.getElementById("summary-tax");
      if (summaryTax) summaryTax.textContent = `$${taxTotalValue.toFixed(2)}`;

      const summaryDiscount = document.getElementById("summary-discount");
      if (summaryDiscount) summaryDiscount.textContent = `$${discount.toFixed(2)}`;
    }

  } else {
    const other = parseFloat(document.querySelector("#order_other_cost")?.value) || 0;
    const exchangeRate = parseFloat(document.querySelector("#order_exchange_rate")?.value) || 1;
    const shipping = parseFloat(document.querySelector("#order_shipping_cost")?.value) || 0;
    const tax = parseFloat(document.querySelector("#order_tax_cost")?.value) || 0;

    total = subtotal + shipping + tax + other;
    const totalMXN = total * exchangeRate;

    const totalCostInput = document.querySelector("#total_order_cost");
    const totalMXNInput = document.querySelector("#total_cost_mxn");

    if (totalCostInput) totalCostInput.value = total.toFixed(2);
    if (totalMXNInput) totalMXNInput.value = exchangeRate ? totalMXN.toFixed(2) : "";
  }

  updateItemTotals(true); // Prevent infinite loop
}
// Reattach listeners
document.addEventListener("turbo:load", function () {
  const subtotalInput = document.querySelector("#sale_order_subtotal") || document.querySelector("#order_subtotal");
  const shippingInput = document.querySelector("#order_shipping_cost");
  const taxInput = document.querySelector("#order_tax_cost");
  const otherInput = document.querySelector("#order_other_cost");
  const exchangeInput = document.querySelector("#order_exchange_rate");
  const taxRate = document.querySelector("#sale_order_tax_rate");

  [subtotalInput, shippingInput, taxInput, otherInput, exchangeInput, taxRate].forEach(input => {
    input?.addEventListener("input", updateTotals);
  });

  // Inicial: calcular desde las filas para poblar subtotal y luego totales
  // Esto evita que los displays aparezcan vacíos hasta que el usuario edite algo.
  try {
    updateItemTotals();
  } catch (e) {
    // fallback seguro si no hay tabla de items presente
    updateTotals();
  }
});

function removeItemRow(row) {
  const destroyField = row.querySelector(".item-destroy-flag");

  if (destroyField) {
    // This row represents a saved record; mark it for deletion
    destroyField.value = "1";
    row.style.display = "none"; // hide it visually
  } else {
    // This is a new unsaved row; remove from DOM
    row.remove();
  }

  updateItemTotals();
  updateTotals();
}
