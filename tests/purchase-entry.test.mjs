import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {
  landedUnitPaise, lineMoney, purchaseTotals, purchaseProblems, canSubmitPurchase,
  purchasePayload, GST_RATES_BPS,
} from '../src/lib/purchase-entry-core.ts';

const read = p => readFileSync(new URL('../' + p, import.meta.url), 'utf8');

const line = (over = {}) => ({
  sku: 'PT-BOSCH-GWS600', name: 'Angle grinder GWS 600', brand: 'Bosch', category: 'Tools',
  model_number: 'GWS 600', hsn: '84672900', gst_bps: 1800, lot_reference: 'LOT-A1',
  quantity: 12, unit_cost_paise: 320000, freight_paise: 12000,
  mrp_paise: 500000, selling_price_paise: 430000, ...over,
});
const purchase = (over = {}) => ({
  supplier: {name: 'Delta Power Tools', gstin: '09AABCU9603R1ZM'},
  invoice_number: 'DPT/2026/5512', invoice_date: '2026-12-10',
  lines: [line()], ...over,
});

test('landed cost adds the line share of freight, matching migration 062', () => {
  assert.equal(landedUnitPaise(line()), 321000);                     // 320000 + 12000/12
  assert.equal(landedUnitPaise(line({freight_paise: 0})), 320000);
  assert.equal(landedUnitPaise(line({freight_paise: 1000, quantity: 3})), 320333);  // floor
  assert.equal(landedUnitPaise(line({quantity: 0})), null);
  assert.equal(landedUnitPaise(line({unit_cost_paise: ''})), null);
  // The SQL does the same arithmetic, so the screen and the FIFO lot agree.
  assert.match(read('supabase/migrations/062_supplier_purchase_workspace.sql'),
    /line\.unit_cost_paise \+ \(line\.freight_paise \/ greatest\(line\.quantity, 1\)\)/);
});

test('line money derives tax and margin from what was entered', () => {
  const m = lineMoney(line());
  assert.equal(m.taxablePaise, 320000 * 12 + 12000);                 // goods plus freight
  assert.equal(m.taxPaise, Math.round(m.taxablePaise * 0.18));
  assert.equal(m.grossPaise, m.taxablePaise + m.taxPaise);
  assert.equal(m.landedUnitPaise, 321000);
  assert.equal(m.landedTotalPaise, 321000 * 12);
  assert.equal(m.marginPaise, 430000 - 321000);
  assert.equal(m.marginPercent, 25.3);

  const blank = lineMoney({});
  for (const v of Object.values(blank)) assert.equal(v, null, 'an empty line invents nothing');
});

test('totals add up across several lines', () => {
  const t = purchaseTotals([line(), line({sku: 'PT-B', quantity: 6, unit_cost_paise: 210000, freight_paise: 6000, selling_price_paise: 289000})]);
  assert.equal(t.lines, 2);
  assert.equal(t.pieces, 18);
  assert.equal(t.taxablePaise, (320000 * 12 + 12000) + (210000 * 6 + 6000));
  assert.equal(t.grossPaise, t.taxablePaise + t.taxPaise);
  assert.equal(t.landedPaise, 321000 * 12 + 211000 * 6);
  assert.equal(t.expectedRevenuePaise, 430000 * 12 + 289000 * 6);
  assert.equal(t.expectedMarginPaise, t.expectedRevenuePaise - t.landedPaise);
  assert.deepEqual(purchaseTotals([]).lines, 0);
});

test('a complete purchase has no problems and can be submitted', () => {
  assert.deepEqual(purchaseProblems(purchase()), []);
  assert.equal(canSubmitPurchase(purchase()), true);
});

test('every missing field is named with the fix for it', () => {
  const problems = purchaseProblems({lines: [{}]});
  const fields = problems.map(p => p.field);
  for (const required of ['supplier.name', 'invoice_number', 'invoice_date', 'sku', 'name', 'hsn', 'gst_bps', 'lot_reference', 'quantity', 'unit_cost_paise', 'selling_price_paise'])
    assert.ok(fields.includes(required), `${required} must be reported`);
  for (const p of problems) {
    assert.ok(p.message.length > 3, p.field);
    assert.ok(p.fix.length > 10, `${p.field} needs an actionable fix`);
  }
  assert.equal(canSubmitPurchase({lines: [{}]}), false);
});

test('a duplicate SKU in one purchase is caught, case-insensitively', () => {
  const problems = purchaseProblems(purchase({lines: [line(), line({sku: 'pt-bosch-gws600'})]}));
  const dup = problems.find(p => p.message.includes('already on line'));
  assert.ok(dup, 'the duplicate must be reported');
  assert.equal(dup.line, 2);
  assert.match(dup.fix, /Combine the two lines/);
});

test('tax and price mistakes are refused rather than published', () => {
  const bad = f => purchaseProblems(purchase({lines: [line(f)]})).map(p => p.message);
  assert.ok(bad({hsn: '12'}).some(m => m.includes('not valid')));
  assert.ok(bad({gst_bps: 1700}).some(m => m.includes('not a standard rate')));
  assert.ok(bad({selling_price_paise: 600000}).some(m => m.includes('above MRP')));
  assert.ok(bad({selling_price_paise: 300000}).some(m => m.includes('below the landed cost')));
  assert.ok(bad({sku: 'bad sku!'}).some(m => m.includes('not valid')));
  assert.ok(purchaseProblems(purchase({supplier: {name: 'X Supplies', gstin: 'NOPE'}})).some(p => p.field === 'supplier.gstin'));
  // Each accepted rate really is accepted.
  for (const rate of GST_RATES_BPS)
    assert.deepEqual(purchaseProblems(purchase({lines: [line({gst_bps: rate, selling_price_paise: 430000})]})), []);
});

test('the payload sends nulls rather than empty strings for optional figures', () => {
  const payload = purchasePayload(purchase({lines: [line({mrp_paise: '', weight_grams: '', warranty_months: '12', sku: 'pt-x'})]}));
  const [l] = payload.lines;
  assert.equal(l.mrp_paise, null);
  assert.equal(l.weight_grams, null);
  assert.equal(l.warranty_months, 12);
  assert.equal(l.sku, 'PT-X', 'SKUs are stored upper-case so matching is predictable');
  assert.equal(payload.id, null);
  assert.equal(payload.supplier.gstin, '09AABCU9603R1ZM');
  assert.equal(purchasePayload({supplier: {name: 'A', gstin: ''}}).supplier.gstin, null);
});

test('migration 062 keeps an approved purchase final and prevents duplicate invoices', () => {
  const sql = read('supabase/migrations/062_supplier_purchase_workspace.sql');
  assert.match(sql, /create unique index supplier_purchases_invoice_key/);
  assert.match(sql, /create unique index supplier_purchase_lines_sku_key/);
  assert.match(sql, /create unique index suppliers_name_key/);
  assert.match(sql, /cannot be reopened/);
  assert.match(sql, /Every line needs a selling price before submission/);
  // Approval must go through the existing receipt review, so FIFO and auditing are unchanged.
  assert.match(sql, /perform review_stock_receipt\(who, rid, true, landed, line\.gst_bps\)/);
  assert.doesNotMatch(sql, /drop (table|function|trigger)/i);
  assert.match(sql, /^begin;/);
  assert.match(sql, /commit;\s*$/);
});

test('the workspace and register are owner-only and never publish before approval', () => {
  const list = read('src/app/admin/inventory/purchases/page.tsx');
  const shell = read('src/app/admin/inventory/purchases/entry-shell.tsx');
  const ui = read('src/app/admin/inventory/purchases/workspace.tsx');

  for (const [name, file] of [['register', list], ['entry', shell]])
    assert.match(file, /if \(!await admin\(\)\) redirect\('\/admin\/login'\)/, `${name} must be owner-only`);

  // An outage must not read as "no purchases".
  assert.match(list, /database problem, not an empty register/);
  assert.match(shell, /database problem, not an empty catalogue/);

  // Approval is an explicit action on a submitted purchase, never automatic.
  assert.match(list, /approve_supplier_purchase/);
  assert.match(list, /reject_supplier_purchase/);
  assert.match(list, /p\.status === 'submitted'/);

  // The screen runs the same rules the server enforces.
  assert.match(ui, /purchaseProblems/);
  assert.match(ui, /purchasePayload/);
  // Picking an existing product fills its saved details, so stock can be replenished without
  // recreating the listing.
  assert.match(ui, /Replenishing an existing product/);
  assert.match(ui, /const pickProduct/);
  // The guided dialog names each missing field and its fix.
  assert.match(ui, /role="dialog"/);
  assert.match(ui, /Fix now/);
});
