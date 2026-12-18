import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {
  sheetCsv, readSheet, parseCsv, rupeesToPaise, draftStatus, SHEET_COLUMNS,
} from '../src/lib/commissioning-sheet-core.ts';

const read = p => readFileSync(new URL('../' + p, import.meta.url), 'utf8');

const draft = (over = {}) => ({
  sku: 'PT-BOSCH-GWS600', name: 'Angle grinder GWS 600', brand: 'Bosch', model_number: 'GWS 600',
  category: 'Tools', subcategory: '', hsn: null, gst_bps: 0,
  reference_mrp_paise: null, price_paise: 0, stock: 0, ...over,
});

test('the export names what each draft still needs', () => {
  assert.equal(draftStatus(draft()), 'Needs selling price, HSN, GST rate, stock');
  assert.equal(draftStatus(draft({price_paise: 430000})), 'Needs HSN, GST rate, stock');
  assert.equal(draftStatus(draft({price_paise: 430000, hsn: '84672900', gst_bps: 1800, stock: 5})), 'Ready to publish');
});

test('the export opens in Excel and leaves unknown figures blank', () => {
  const csv = sheetCsv([draft(), draft({sku: 'PT-X', price_paise: 430000, hsn: '84672900', gst_bps: 1800, stock: 5, reference_mrp_paise: 500000})]);
  assert.ok(csv.startsWith('\uFEFF'), 'a BOM so Excel reads it as UTF-8');
  const lines = csv.replace(/^\uFEFF/, '').trim().split('\r\n');
  assert.equal(lines[0], SHEET_COLUMNS.join(','));
  // An unpriced draft exports empty cells, never a zero that looks like a decision.
  const [, first, second] = lines;
  assert.match(first, /^PT-BOSCH-GWS600,Angle grinder GWS 600,Bosch,GWS 600,Tools,,,,,,0,"Needs /);
  assert.match(second, /PT-X.*,84672900,18,5000\.00,4300\.00,5,Ready to publish/);
});

test('a formula in a product name cannot execute when the sheet is opened', () => {
  const csv = sheetCsv([draft({sku: '=cmd|calc', name: '@SUM(A1:A9)'})]);
  assert.match(csv, /'=cmd\|calc/);
  assert.match(csv, /'@SUM\(A1:A9\)/);
});

test('rupees are read the way a person types them', () => {
  assert.equal(rupeesToPaise('1234'), 123400);
  assert.equal(rupeesToPaise('1,234.50'), 123450);
  assert.equal(rupeesToPaise(' ₹1234.5 '), 123450);
  assert.equal(rupeesToPaise(''), null);
  assert.equal(rupeesToPaise('   '), null);
  for (const bad of ['abc', '12.345', '-5', '1e4']) assert.throws(() => rupeesToPaise(bad), bad);
});

test('a filled sheet round-trips back into updates', () => {
  const csv = [
    SHEET_COLUMNS.join(','),
    'PT-BOSCH-GWS600,Angle grinder GWS 600,Bosch,GWS 600,Tools,,84672900,18,"5,000.00","4,300.00",0,Needs stock',
  ].join('\r\n');
  const {updates, issues, skipped} = readSheet(csv);
  assert.deepEqual(issues, []);
  assert.equal(skipped, 0);
  assert.deepEqual(updates, [{
    sku: 'PT-BOSCH-GWS600', hsn: '84672900', gst_bps: 1800,
    price_paise: 430000, mrp_paise: 500000,
    name: 'Angle grinder GWS 600', brand: 'Bosch', model_number: 'GWS 600', category: 'Tools',
  }]);
});

test('a blank cell supplies nothing rather than a zero', () => {
  const csv = [SHEET_COLUMNS.join(','), 'PT-X,,,,,,,,,,0,'].join('\r\n');
  const {updates, skipped} = readSheet(csv);
  assert.deepEqual(updates, [], 'a row with only a SKU supplies nothing');
  assert.equal(skipped, 1);

  const partial = readSheet([SHEET_COLUMNS.join(','), 'PT-X,,,,,,84672900,,,,0,'].join('\r\n'));
  assert.deepEqual(partial.updates, [{sku: 'PT-X', hsn: '84672900'}],
    'only the cells that were filled are sent');
});

test('bad commercial data is reported per row, not quietly accepted', () => {
  const csv = [
    SHEET_COLUMNS.join(','),
    'PT-A,,,,,,12,,,,0,',                    // HSN too short
    'PT-B,,,,,,84672900,17,,,0,',            // not a standard GST rate
    'PT-C,,,,,,84672900,18,,abc,0,',         // price is not an amount
    'PT-D,,,,,,84672900,18,"100.00","200.00",0,',   // selling price above MRP
  ].join('\r\n');
  const {issues} = readSheet(csv);
  const messages = issues.map(i => `${i.sku}: ${i.message}`);
  assert.ok(messages.some(m => m.startsWith('PT-A') && m.includes('4 to 8 digits')));
  assert.ok(messages.some(m => m.startsWith('PT-B') && m.includes('not a standard rate')));
  assert.ok(messages.some(m => m.startsWith('PT-C') && m.includes('not an amount')));
  assert.ok(messages.some(m => m.startsWith('PT-D') && m.includes('above MRP')));
  for (const issue of issues) assert.ok(issue.row >= 2, 'rows are numbered as the spreadsheet shows them');
});

test('a sheet without a SKU column is refused with a usable message', () => {
  const {issues, updates} = readSheet('Name,Price\nThing,100');
  assert.deepEqual(updates, []);
  assert.match(issues[0].message, /No "SKU" column/);
  assert.match(readSheet('').issues[0].message, /empty/);
});

test('the parser handles quotes, embedded commas and CRLF', () => {
  const rows = parseCsv('a,b\r\n"x, y","he said ""hi"""\r\n\r\n');
  assert.deepEqual(rows, [['a', 'b'], ['x, y', 'he said "hi"']]);
});

test('migration 063 creates drafts that are not sellable and publishes only what is complete', () => {
  const sql = read('supabase/migrations/063_commercial_commissioning.sql');
  // A draft is inactive with no price and no stock.
  assert.match(sql, /values \(r\.proposed_sku, r\.name, '', 0, 0, false/);
  // Repeating the action must never overwrite a configured product.
  assert.match(sql, /skipped := skipped \+ 1;/);
  // Publication is gated on genuinely sellable state, with the reason returned.
  for (const reason of ['no selling price', 'no valid HSN code', 'no GST rate', 'no stock received'])
    assert.ok(sql.includes(reason), `${reason} must be reported`);
  // A blank cell must not clear a stored value.
  assert.match(sql, /coalesce\(nullif\(trim\(row->>'name'\),''\), name\)/);
  assert.doesNotMatch(sql, /drop (table|function)/i);
});

test('client handover has 169 unique SKUs and blank commercial fields',()=>{
 const csv=readFileSync('private-catalogue/Pratap-Client-Pricing-169.csv','utf8');
 const rows=parseCsv(csv);
 assert.equal(rows.length,170);
 assert.equal(new Set(rows.slice(1).map(r=>r[0])).size,169);
 assert.deepEqual(readSheet(csv),{issues:[],updates:[],skipped:169});
 const priced=rows[1];priced[7]='123.00';
 assert.deepEqual(readSheet([rows[0],priced].map(r=>r.map(x=>JSON.stringify(x)).join(',')).join('\n')).updates,[{sku:priced[0],price_paise:12300}]);
});
test('duplicate spreadsheet SKUs and unterminated quotes are rejected',()=>{
 assert.equal(readSheet('SKU,HSN\nPT-X,1234\npt-x,5678').issues[0].row,3);
 assert.throws(()=>readSheet('SKU,HSN\nPT-X,"1234'),/Unclosed/);
});
