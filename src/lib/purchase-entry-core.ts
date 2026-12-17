/* Rules for the supplier purchase workspace.

   Pure: no database, no network. The same rules run in the browser as the owner types and on the
   server before anything is saved, so the guided "what is missing" dialog and the server refusal
   can never disagree.

   Money is in paise throughout. Nothing here invents a price, a margin or a tax rate: every
   figure is derived from what the owner entered on the supplier invoice. */

export type PurchaseLineInput = {
  sku?: string; name?: string; brand?: string; category?: string; subcategory?: string;
  model_number?: string; hsn?: string; gst_bps?: number | string;
  lot_reference?: string; quantity?: number | string;
  unit_cost_paise?: number | string; freight_paise?: number | string;
  mrp_paise?: number | string | null; selling_price_paise?: number | string | null;
  weight_grams?: number | string | null; length_mm?: number | string | null;
  width_mm?: number | string | null; height_mm?: number | string | null;
  warranty_months?: number | string | null;
  product_id?: string | null;
};

export type SupplierInput = {
  name?: string; gstin?: string | null; address?: string; contact_name?: string;
  phone?: string; email?: string;
};

export type PurchaseInput = {
  id?: string | null; supplier?: SupplierInput;
  invoice_number?: string; invoice_date?: string; notes?: string;
  lines?: PurchaseLineInput[];
};

export type Problem = {field: string; line: number | null; message: string; fix: string};

const SKU = /^[A-Za-z0-9][A-Za-z0-9._-]{1,63}$/;
const HSN = /^[0-9]{4,8}$/;
const GSTIN = /^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$/;
const DATE = /^\d{4}-\d{2}-\d{2}$/;

const num = (v: unknown): number | null => {
  if (v === null || v === undefined || v === '') return null;
  const n = typeof v === 'number' ? v : Number(String(v).trim());
  return Number.isFinite(n) ? n : null;
};
const whole = (v: unknown): number | null => {
  const n = num(v);
  return n !== null && Number.isInteger(n) ? n : null;
};
const text = (v: unknown) => String(v ?? '').trim();

/* GST accepted on a purchase line. Anything else is a typing error, not a rate. */
export const GST_RATES_BPS = [0, 50, 300, 500, 1200, 1800, 2800] as const;

/* Landed cost per piece: the invoice price plus this line's share of freight.
   Matches the SQL in migration 062 exactly, which is what writes the FIFO lot. */
export function landedUnitPaise(line: PurchaseLineInput): number | null {
  const unit = whole(line.unit_cost_paise);
  const quantity = whole(line.quantity);
  if (unit === null || quantity === null || quantity <= 0) return null;
  const freight = whole(line.freight_paise) ?? 0;
  return unit + Math.floor(freight / quantity);
}

export type LineMoney = {
  landedUnitPaise: number | null; landedTotalPaise: number | null;
  taxablePaise: number | null; taxPaise: number | null; grossPaise: number | null;
  marginPaise: number | null; marginPercent: number | null;
};

/* The purchase price on a supplier invoice is the taxable value; GST is added on top. */
export function lineMoney(line: PurchaseLineInput): LineMoney {
  const quantity = whole(line.quantity);
  const unit = whole(line.unit_cost_paise);
  const gstBps = whole(line.gst_bps);
  const selling = whole(line.selling_price_paise);
  const landedUnit = landedUnitPaise(line);

  const taxable = quantity !== null && unit !== null ? unit * quantity : null;
  const freight = whole(line.freight_paise) ?? 0;
  const taxableWithFreight = taxable === null ? null : taxable + freight;
  const tax = taxableWithFreight !== null && gstBps !== null
    ? Math.round((taxableWithFreight * gstBps) / 10000) : null;

  return {
    landedUnitPaise: landedUnit,
    landedTotalPaise: landedUnit !== null && quantity !== null ? landedUnit * quantity : null,
    taxablePaise: taxableWithFreight,
    taxPaise: tax,
    grossPaise: taxableWithFreight !== null && tax !== null ? taxableWithFreight + tax : null,
    marginPaise: selling !== null && landedUnit !== null ? selling - landedUnit : null,
    marginPercent: selling !== null && landedUnit !== null && selling > 0
      ? Math.round(((selling - landedUnit) / selling) * 1000) / 10 : null,
  };
}

export type PurchaseTotals = {
  lines: number; pieces: number;
  taxablePaise: number; taxPaise: number; grossPaise: number;
  landedPaise: number; expectedRevenuePaise: number; expectedMarginPaise: number;
};

export function purchaseTotals(lines: PurchaseLineInput[] = []): PurchaseTotals {
  return lines.reduce<PurchaseTotals>((sum, line) => {
    const money = lineMoney(line);
    const quantity = whole(line.quantity) ?? 0;
    const selling = whole(line.selling_price_paise) ?? 0;
    return {
      lines: sum.lines + 1,
      pieces: sum.pieces + quantity,
      taxablePaise: sum.taxablePaise + (money.taxablePaise ?? 0),
      taxPaise: sum.taxPaise + (money.taxPaise ?? 0),
      grossPaise: sum.grossPaise + (money.grossPaise ?? 0),
      landedPaise: sum.landedPaise + (money.landedTotalPaise ?? 0),
      expectedRevenuePaise: sum.expectedRevenuePaise + selling * quantity,
      expectedMarginPaise: sum.expectedMarginPaise + (selling * quantity - (money.landedTotalPaise ?? 0)),
    };
  }, {lines: 0, pieces: 0, taxablePaise: 0, taxPaise: 0, grossPaise: 0,
    landedPaise: 0, expectedRevenuePaise: 0, expectedMarginPaise: 0});
}

/* Everything that would stop this purchase being saved or approved, with the field to fix and
   what to do about it. This is what feeds the guided dialog. */
export function purchaseProblems(input: PurchaseInput): Problem[] {
  const problems: Problem[] = [];
  const add = (field: string, line: number | null, message: string, fix: string) =>
    problems.push({field, line, message, fix});

  const supplierName = text(input.supplier?.name);
  if (supplierName.length < 2)
    add('supplier.name', null, 'No supplier selected', 'Choose a supplier or type a new supplier name.');
  const gstin = text(input.supplier?.gstin);
  if (gstin && !GSTIN.test(gstin))
    add('supplier.gstin', null, 'Supplier GSTIN is not valid', 'Enter the 15-character GSTIN, or leave it empty.');

  if (!text(input.invoice_number))
    add('invoice_number', null, 'No supplier invoice number', 'Enter the number printed on the supplier invoice.');
  const date = text(input.invoice_date);
  if (!DATE.test(date)) add('invoice_date', null, 'No supplier invoice date', 'Pick the date on the supplier invoice.');

  const lines = input.lines ?? [];
  if (!lines.length) add('lines', null, 'The purchase has no products', 'Add at least one product line.');

  const seen = new Map<string, number>();
  lines.forEach((line, index) => {
    const n = index + 1;
    const sku = text(line.sku).toUpperCase();
    if (!sku) add('sku', n, 'No SKU', 'Enter a unique SKU, or pick an existing product.');
    else if (!SKU.test(sku)) add('sku', n, `SKU "${line.sku}" is not valid`, 'Use letters, digits, dot, dash or underscore only.');
    else if (seen.has(sku)) add('sku', n, `SKU ${sku} is already on line ${seen.get(sku)}`, 'Combine the two lines, or correct the SKU.');
    else seen.set(sku, n);

    if (text(line.name).length < 2) add('name', n, 'No product name', 'Enter the product name as it should appear in the catalogue.');

    const hsn = text(line.hsn);
    if (!hsn) add('hsn', n, 'No HSN code', 'Enter the HSN printed on the supplier invoice. GST cannot be computed without it.');
    else if (!HSN.test(hsn)) add('hsn', n, `HSN "${hsn}" is not valid`, 'An HSN code is 4 to 8 digits.');

    const gstBps = whole(line.gst_bps);
    if (gstBps === null) add('gst_bps', n, 'No GST rate', 'Choose the GST rate from the supplier invoice.');
    else if (!GST_RATES_BPS.includes(gstBps as (typeof GST_RATES_BPS)[number]))
      add('gst_bps', n, `GST rate ${gstBps / 100}% is not a standard rate`, 'Choose 0, 0.5, 3, 5, 12, 18 or 28 percent.');

    if (!text(line.lot_reference)) add('lot_reference', n, 'No lot number', 'Enter the lot or batch reference for this delivery.');

    const quantity = whole(line.quantity);
    if (quantity === null || quantity < 1) add('quantity', n, 'No piece count', 'Enter how many pieces arrived.');

    const unit = whole(line.unit_cost_paise);
    if (unit === null || unit < 0) add('unit_cost_paise', n, 'No purchase price', 'Enter the price per piece on the supplier invoice.');

    const selling = whole(line.selling_price_paise);
    if (selling === null || selling <= 0)
      add('selling_price_paise', n, 'No selling price', 'Enter the selling price. A product cannot be published without one.');

    const mrp = whole(line.mrp_paise);
    if (mrp !== null && selling !== null && selling > mrp)
      add('selling_price_paise', n, 'Selling price is above MRP', 'Lower the selling price, or correct the MRP.');

    const landed = landedUnitPaise(line);
    if (landed !== null && selling !== null && selling < landed)
      add('selling_price_paise', n, `Selling price is below the landed cost of ${(landed / 100).toFixed(2)}`,
        'This line would sell at a loss. Raise the selling price, or confirm it is intentional.');
  });

  return problems;
}

export const canSubmitPurchase = (input: PurchaseInput) => purchaseProblems(input).length === 0;

/* What the server is sent. Blank optional values become null rather than empty strings, so the
   column checks in migration 062 see an absent value instead of a malformed one. */
export function purchasePayload(input: PurchaseInput) {
  const optional = (v: unknown) => {
    const n = whole(v);
    return n === null ? null : n;
  };
  return {
    id: text(input.id) || null,
    supplier: {
      name: text(input.supplier?.name),
      gstin: text(input.supplier?.gstin) || null,
      address: text(input.supplier?.address),
      contact_name: text(input.supplier?.contact_name),
      phone: text(input.supplier?.phone),
      email: text(input.supplier?.email),
    },
    invoice_number: text(input.invoice_number),
    invoice_date: text(input.invoice_date),
    notes: text(input.notes),
    lines: (input.lines ?? []).map(line => ({
      product_id: text(line.product_id) || null,
      sku: text(line.sku).toUpperCase(),
      name: text(line.name),
      brand: text(line.brand),
      category: text(line.category),
      subcategory: text(line.subcategory),
      model_number: text(line.model_number),
      hsn: text(line.hsn),
      gst_bps: whole(line.gst_bps) ?? 0,
      lot_reference: text(line.lot_reference),
      quantity: whole(line.quantity) ?? 0,
      unit_cost_paise: whole(line.unit_cost_paise) ?? 0,
      freight_paise: whole(line.freight_paise) ?? 0,
      mrp_paise: optional(line.mrp_paise),
      selling_price_paise: optional(line.selling_price_paise),
      weight_grams: optional(line.weight_grams),
      length_mm: optional(line.length_mm),
      width_mm: optional(line.width_mm),
      height_mm: optional(line.height_mm),
      warranty_months: optional(line.warranty_months),
    })),
  };
}
