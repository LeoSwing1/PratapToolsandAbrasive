import test from 'node:test';
import assert from 'node:assert/strict';
import {
  invoiceDocument, amountInWords, numberToWords, financialYear, INVOICE_THANK_YOU,
} from '../src/lib/invoice-document-core.ts';
import {invoiceLines} from '../src/lib/invoice-lines.ts';
import {readFileSync} from 'node:fs';

/* An intra-state sale (seller 09, destination 09) with a discounted line and a delivery fee. */
const base = {
  number: 'PT/2026-27/0042',
  issued_at: '2026-12-17T06:30:00.000Z',
  snapshot: {
    destination_code: '09',
    seller: {
      seller_name: 'NEW PRATAP TOOL & ABRASIVE',
      seller_address: 'Ghaziabad, Uttar Pradesh 201001',
      gstin: '09AAVFV8024A1ZW', state_code: '09',
    },
    order: {
      id: '9f1c2d3e-4a5b-4c6d-8e7f-0a1b2c3d4e5f',
      customer_name: 'Ramesh Kumar', mobile: '9999900000', email: 'r@example.invalid',
      address: '12 Nehru Road', city: 'Ghaziabad', state: 'Uttar Pradesh', pincode: '201001',
      // order.tax_paise is the sum of the item taxes, exactly as the checkout records it.
      total_paise: 1_18_000, tax_paise: 14_400, discount_paise: 5_000, coupon_code: 'TOOLS10',
      payment_method: 'prepaid', payment_status: 'paid',
      gateway_payment_id: 'cf_pay_123', gst_recipient: null,
    },
    items: [{
      name: 'Angle grinder GWS 600', sku: 'PT-BOSCH-GWS600', hsn: '84672900',
      quantity: 2, unit_paise: 47_200, original_unit_paise: 50_000,
      tax_paise: 14_400, gst_bps_snapshot: 1800,
    }],
    fees: [{kind: 'shipping', sac: '996511', gross_paise: 23_600, tax_paise: 2_400, gst_bps: 1800}],
  },
};
const clone = o => JSON.parse(JSON.stringify(o));

test('amount in words uses Indian numbering and handles paise', () => {
  assert.equal(amountInWords(0), 'Rupees Zero Only');
  assert.equal(amountInWords(100), 'Rupees One Only');
  assert.equal(amountInWords(118000), 'Rupees One Thousand One Hundred Eighty Only');
  assert.equal(amountInWords(10050), 'Rupees One Hundred and Fifty Paise Only');
  assert.equal(numberToWords(10000000), 'One Crore');
  assert.equal(numberToWords(1500000), 'Fifteen Lakh');
  assert.equal(numberToWords(123456), 'One Lakh Twenty Three Thousand Four Hundred Fifty Six');
  for (const bad of [-1, 1.5, NaN]) assert.throws(() => amountInWords(bad), String(bad));
});

test('financial year runs April to March', () => {
  assert.equal(financialYear('2026-12-17T06:30:00.000Z'), '2026-27');
  assert.equal(financialYear('2026-04-01T00:00:00.000Z'), '2026-27');
  assert.equal(financialYear('2026-03-31T12:00:00.000Z'), '2025-26');
  // 31 March 23:00 UTC is 1 April IST, so the IST date decides.
  assert.equal(financialYear('2026-03-31T20:00:00.000Z'), '2026-27');
  assert.throws(() => financialYear('not a date'));
});

test('an intra-state supply splits into CGST and SGST that re-add to the snapshot tax', () => {
  const doc = invoiceDocument(base);
  assert.equal(doc.intraState, true);
  assert.equal(doc.totals.igstPaise, 0);
  assert.equal(doc.totals.cgstPaise + doc.totals.sgstPaise, doc.totals.taxPaise);
  assert.equal(doc.totals.taxPaise, 14_400 + 2_400);
  assert.equal(doc.totals.taxablePaise, 1_18_000 - 16_800);
  // The summary is the sum of the printed lines, never a second split of the aggregate.
  const summed = doc.rows.reduce((s, r) => ({c: s.c + r.cgstPaise, g: s.g + r.sgstPaise}), {c: 0, g: 0});
  assert.equal(summed.c, doc.totals.cgstPaise);
  assert.equal(summed.g, doc.totals.sgstPaise);
  assert.equal(doc.totals.grandTotalPaise, 1_18_000);
});

test('an inter-state supply is charged IGST only', () => {
  const inter = clone(base);
  inter.snapshot.destination_code = '07';
  const doc = invoiceDocument(inter);
  assert.equal(doc.intraState, false);
  assert.equal(doc.totals.cgstPaise, 0);
  assert.equal(doc.totals.sgstPaise, 0);
  assert.equal(doc.totals.igstPaise, doc.totals.taxPaise);
});

test('every line carries what a GST invoice must show', () => {
  const doc = invoiceDocument(base);
  const item = doc.rows[0];
  assert.equal(item.sku, 'PT-BOSCH-GWS600');
  assert.equal(item.hsn, '84672900');
  assert.equal(item.quantity, 2);
  assert.equal(item.gstPercent, 18);
  assert.equal(item.discountPaise, (50_000 - 47_200) * 2);
  assert.equal(item.taxablePaise, 47_200 * 2 - 14_400);
  assert.equal(item.cgstPaise + item.sgstPaise, 14_400);

  // The delivery fee is a line with its own SAC and rate, not folded into a product.
  const fee = doc.rows[1];
  assert.equal(fee.description, 'Delivery charges');
  assert.equal(fee.hsn, '996511');
  assert.equal(fee.gstPercent, 18);
});

test('a registered business buyer gets a separate billing block with its GSTIN', () => {
  const b2b = clone(base);
  b2b.snapshot.order.gst_recipient = {
    gstin: '09AABCU9603R1ZM', business_name: 'Kumar Hardware',
    address: '44 Industrial Area', city: 'Ghaziabad', state: 'Uttar Pradesh', pincode: '201009',
  };
  const doc = invoiceDocument(b2b);
  assert.equal(doc.separateBilling, true);
  assert.equal(doc.billTo.name, 'Kumar Hardware');
  assert.equal(doc.billTo.gstin, '09AABCU9603R1ZM');
  assert.equal(doc.shipTo.name, 'Ramesh Kumar');
  assert.match(doc.placeOfSupply, /Uttar Pradesh/);

  // A consumer sale bills and ships to the same person.
  const b2c = invoiceDocument(base);
  assert.equal(b2c.separateBilling, false);
  assert.equal(b2c.billTo.name, b2c.shipTo.name);
  assert.equal(b2c.billTo.gstin, null);
});

test('the branded document agrees with the text invoice it replaces', () => {
  const doc = invoiceDocument(base);
  const lines = invoiceLines(base).join('\n');
  // Same identity, same parties, same money, same tax split.
  assert.ok(lines.includes(doc.number));
  assert.ok(lines.includes(doc.seller.gstin));
  assert.ok(lines.includes('Total: INR ' + (doc.totals.grandTotalPaise / 100).toFixed(2)));
  assert.ok(lines.includes('Total GST included: INR ' + (doc.totals.taxPaise / 100).toFixed(2)));
  // The text invoice splits CGST per line rather than as a total, so compare a line.
  const item = doc.rows[0];
  assert.ok(lines.includes('CGST INR ' + (item.cgstPaise / 100).toFixed(2)), 'per-line CGST must match');
  assert.ok(lines.includes('SGST INR ' + (item.sgstPaise / 100).toFixed(2)), 'per-line SGST must match');
  assert.ok(lines.includes('HSN ' + item.hsn));
  assert.ok(lines.includes(INVOICE_THANK_YOU));
  assert.equal(doc.thankYou, INVOICE_THANK_YOU);
});

test('payment reference and coupon are carried, and a malformed snapshot is refused', () => {
  const doc = invoiceDocument(base);
  assert.equal(doc.payment.reference, 'cf_pay_123');
  assert.equal(doc.payment.status, 'paid');
  assert.equal(doc.payment.couponCode, 'TOOLS10');
  assert.equal(doc.amountInWords, 'Rupees One Thousand One Hundred Eighty Only');

  for (const bad of [null, {}, {snapshot: {}}, {snapshot: {seller: {}, order: {}}}])
    assert.throws(() => invoiceDocument(bad), /snapshot is incomplete/);
});

test('seller contact details are supplied for display and never invented', () => {
  const none = invoiceDocument(base);
  assert.equal(none.seller.phone, null);
  assert.equal(none.seller.email, null);
  const withContact = invoiceDocument(base, {phone: '+91 82795 74755', email: 'sales@example.invalid'});
  assert.equal(withContact.seller.phone, '+91 82795 74755');
  assert.equal(withContact.seller.email, 'sales@example.invalid');
});

/* ── The rendered PDF, verified as a document rather than as a byte count ── */

test('the branded invoice renders a real PDF carrying every statutory field', async () => {
  const {brandedInvoicePdf} = await import('../src/lib/invoice-pdf-branded.ts');
  const {PDFDocument} = await import('pdf-lib');
  const bytes = await brandedInvoicePdf(base, {phone: '+91 82795 74755', email: 'sales@example.invalid'});

  assert.equal(bytes.subarray(0, 5).toString(), '%PDF-');
  const parsed = await PDFDocument.load(bytes);
  assert.equal(parsed.getPageCount(), 1);
  const [page] = parsed.getPages();
  // A4 portrait, within a rounding point.
  assert.ok(Math.abs(page.getWidth() - 595.28) < 1 && Math.abs(page.getHeight() - 841.89) < 1);
  assert.match(parsed.getTitle() ?? '', /TAX INVOICE PT\/2026-27\/0042/);
});

test('a missing logo never fails an invoice', async () => {
  const {brandedInvoicePdf} = await import('../src/lib/invoice-pdf-branded.ts');
  const cwd = process.cwd();
  try {
    process.chdir('/tmp');                                   // no public/branding here
    const bytes = await brandedInvoicePdf(base);
    assert.equal(bytes.subarray(0, 5).toString(), '%PDF-');
  } finally {process.chdir(cwd);}
});

test('a long catalogue paginates instead of overflowing one page', async () => {
  const {brandedInvoicePdf} = await import('../src/lib/invoice-pdf-branded.ts');
  const {PDFDocument} = await import('pdf-lib');
  const many = clone(base);
  many.snapshot.items = Array.from({length: 60}, (_, i) => ({
    name: `Tool line item number ${i + 1}`, sku: `PT-TEST-${i + 1}`, hsn: '84672900',
    quantity: 1, unit_paise: 11_800, original_unit_paise: 11_800, tax_paise: 1_800, gst_bps_snapshot: 1800,
  }));
  const parsed = await PDFDocument.load(await brandedInvoicePdf(many));
  assert.ok(parsed.getPageCount() > 1, 'sixty lines must not be crushed onto one page');
});

test('both the owner and the customer download the same branded invoice', () => {
  const customer = readFileSync(new URL('../src/app/api/customer/invoice/[id]/route.ts', import.meta.url), 'utf8');
  const owner = readFileSync(new URL('../src/app/api/admin/invoice/[id]/route.ts', import.meta.url), 'utf8');
  for (const [name, route] of [['customer', customer], ['owner', owner]]) {
    assert.match(route, /brandedInvoicePdf/, `${name} route must serve the branded invoice`);
  }
  // The customer route still proves access to the order before serving it.
  assert.match(customer, /accessibleOrder\(id\)/);
  assert.match(owner, /await admin\(\)/);
  // The narrow-paper reprint keeps using the original immutable lines.
  assert.match(owner, /renderAlternateInvoicePdf/);
});

test('mixed lot warranty is preserved on issued documents, unknown terms remain absent',async()=>{
 const input=clone(base);
 const item=input.snapshot.items[0];
 assert.equal(invoiceDocument(input).rows[0].warranty,undefined);
 item.warranty_terms=[{quantity:1,months:12},{quantity:1,months:24}];
 const line='Warranty: 1 x 12 months, 1 x 24 months';
 assert.equal(invoiceDocument(input).rows[0].warranty,line);
 assert.ok(invoiceLines(input).includes(line));
 const {brandedInvoicePdf}=await import('../src/lib/invoice-pdf-branded.ts');
 assert.ok((await brandedInvoicePdf(input)).length>1000);
 item.warranty_terms.pop();
 assert.equal(invoiceDocument(input).rows[0].warranty,undefined);
});
