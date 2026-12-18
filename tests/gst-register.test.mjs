import test from 'node:test';
import assert from 'node:assert/strict';
import {
  buildRegister, registerCsv, returnPeriod, availablePeriods, availableYears, REGISTER_COLUMNS,
} from '../src/lib/gst-register-core.ts';

const invoice = (over = {}) => {
  const {number = 'PT/2026-27/0001', issued_at = '2026-12-17T06:30:00.000Z',
    destination_code = '09', total_paise = 118000, tax_paise = 18000, customer_name = 'Ramesh Kumar',
    gst_recipient = null, payment_status = 'paid'} = over;
  return {
    number, issued_at,
    snapshot: {
      destination_code,
      seller: {seller_name: 'NEW PRATAP TOOL & ABRASIVE', seller_address: 'Ghaziabad', gstin: '09AAVFV8024A1ZW', state_code: '09'},
      order: {
        id: '9f1c2d3e-4a5b-4c6d-8e7f-0a1b2c3d4e5f', customer_name, mobile: '9999900000', email: 'r@x.invalid',
        address: '12 Road', city: 'Ghaziabad', state: 'Uttar Pradesh', pincode: '201001',
        total_paise, tax_paise, discount_paise: 0, payment_method: 'prepaid', payment_status, gst_recipient,
      },
      items: [{name: 'Grinder', sku: 'PT-X', hsn: '84672900', quantity: 1,
        unit_paise: total_paise, original_unit_paise: total_paise, tax_paise, gst_bps_snapshot: 1800}],
      fees: [],
    },
  };
};

test('the return period is the IST calendar month of supply', () => {
  assert.equal(returnPeriod('2026-12-17T06:30:00.000Z'), '2026-12');
  // 23:00 UTC on 31 December is 1 January IST, so it files in the next period.
  assert.equal(returnPeriod('2026-12-31T20:00:00.000Z'), '2027-01');
  assert.throws(() => returnPeriod('nonsense'));
});

test('an intra-state sale splits CGST and SGST; an inter-state sale reports IGST', () => {
  const {rows, totals} = buildRegister([invoice(), invoice({number: 'PT/2026-27/0002', destination_code: '07'})]);
  assert.equal(rows.length, 2);
  assert.equal(rows[0].intraState, true);
  assert.equal(rows[0].cgstPaise + rows[0].sgstPaise, 18000);
  assert.equal(rows[0].igstPaise, 0);
  assert.equal(rows[1].intraState, false);
  assert.equal(rows[1].igstPaise, 18000);
  assert.equal(totals.invoices, 2);
  assert.equal(totals.taxPaise, 36000);
  assert.equal(totals.cgstPaise + totals.sgstPaise + totals.igstPaise, totals.taxPaise);
});

test('rows are ordered by issue date and can be filtered by period or financial year', () => {
  const invoices = [
    invoice({number: 'B', issued_at: '2026-12-02T05:00:00.000Z'}),
    invoice({number: 'A', issued_at: '2026-11-02T05:00:00.000Z'}),
    invoice({number: 'C', issued_at: '2027-05-02T05:00:00.000Z'}),
  ];
  assert.deepEqual(buildRegister(invoices).rows.map(r => r.number), ['A', 'B', 'C']);
  assert.deepEqual(buildRegister(invoices, {period: '2026-12'}).rows.map(r => r.number), ['B']);
  assert.deepEqual(buildRegister(invoices, {financialYear: '2026-27'}).rows.map(r => r.number), ['A', 'B']);
  assert.deepEqual(buildRegister(invoices, {financialYear: '2027-28'}).rows.map(r => r.number), ['C']);
  assert.deepEqual(availablePeriods(invoices), ['2027-05', '2026-12', '2026-11']);
  assert.deepEqual(availableYears(invoices), ['2027-28', '2026-27']);
});

test('an unreadable invoice is reported, never silently dropped from a tax register', () => {
  const result = buildRegister([invoice(), {number: 'BROKEN', issued_at: '2026-12-01T00:00:00.000Z'}]);
  assert.equal(result.rows.length, 1);
  assert.deepEqual(result.unreadable, ['BROKEN']);
  assert.equal(result.totals.invoices, 1, 'totals must cover only what could be read');
});

test('a business buyer is listed with its own name and GSTIN', () => {
  const b2b = invoice({
    customer_name: 'Ramesh Kumar',
    gst_recipient: {gstin: '09AABCU9603R1ZM', business_name: 'Kumar Hardware',
      address: '44 Industrial Area', city: 'Ghaziabad', state: 'Uttar Pradesh', pincode: '201009'},
  });
  const [row] = buildRegister([b2b]).rows;
  assert.equal(row.customer, 'Kumar Hardware');
  assert.equal(row.gstin, '09AABCU9603R1ZM');
  const [consumer] = buildRegister([invoice()]).rows;
  assert.equal(consumer.gstin, null);
});

test('the export carries every filing column and a totals line', () => {
  const csv = registerCsv(buildRegister([invoice(), invoice({number: 'PT/2026-27/0002', destination_code: '07'})]));
  const lines = csv.trim().split('\r\n');
  assert.equal(lines[0], REGISTER_COLUMNS.join(','));
  assert.equal(lines.length, 4, 'header, two invoices and a total');
  assert.match(lines[1], /PT\/2026-27\/0001/);
  assert.match(lines[1], /Intra-state/);
  assert.match(lines[2], /Inter-state/);
  assert.match(lines[3], /^Total,/);
  assert.match(lines[3], /2 invoices/);
  assert.match(csv, /1180\.00/);
});

test('a spreadsheet formula in a name cannot execute when the export is opened', () => {
  const nasty = invoice({number: '=cmd|calc', customer_name: '@SUM(A1:A9)'});
  const csv = registerCsv(buildRegister([nasty]));
  assert.match(csv, /'=cmd\|calc/);
  assert.match(csv, /'@SUM\(A1:A9\)/);
  assert.doesNotMatch(csv, /(^|,)=cmd/m);
});

test('an empty register is valid and totals to zero', () => {
  const result = buildRegister([]);
  assert.deepEqual(result.rows, []);
  assert.equal(result.totals.invoices, 0);
  assert.equal(result.totals.totalPaise, 0);
  assert.match(registerCsv(result).trim().split('\r\n')[1], /^Total,/);
});

test('the owner register page and export are owner-only and report outages honestly', async () => {
  const {readFileSync} = await import('node:fs');
  const read = p => readFileSync(new URL('../' + p, import.meta.url), 'utf8');

  const page = read('src/app/admin/billing/gst-bills/page.tsx');
  assert.match(page, /if \(!await admin\(\)\) redirect\('\/admin\/login'\)/);
  // An outage must not read as an empty tax register.
  assert.match(page, /database problem, not an empty register/);
  assert.match(page, /unreadable\.length/);
  for (const column of ['CGST', 'SGST', 'IGST', 'Taxable', 'Customer'])
    assert.ok(page.includes(`<th>${column}</th>`), `${column} column must be shown`);

  const route = read('src/app/api/admin/gst-register/route.ts');
  assert.match(route, /if \(!await admin\(\)\) return new Response\(null, \{status: 403/);
  assert.match(route, /text\/csv/);
  assert.match(route, /no-store/);
  // Period and year are validated, not interpolated as free text.
  assert.match(route, /\/\^\\d\{4\}-\\d\{2\}\$\//);
});

test('the IST date and financial year switch together in the CSV',()=>{
 const report=buildRegister([invoice({issued_at:'2026-03-31T18:30:00Z'})]);
 assert.match(registerCsv(report),/,2026-04-01,2026-27,2026-04,/);
});
test('invoices are complete beyond 5000 rows even under a smaller PostgREST cap',async()=>{
 const {allInvoices}=await import('../src/lib/gst-register-core.ts');
 const data=Array.from({length:5027},(_,i)=>({order_id:String(i)}));
 assert.deepEqual(await allInvoices(async start=>({rows:data.slice(start,start+57),total:data.length})),data);
 await assert.rejects(()=>allInvoices(async()=>({rows:[],total:7})),/changed/);
 await assert.rejects(()=>allInvoices(async()=>({rows:[data[0]],total:2})),/Duplicate/);
});
