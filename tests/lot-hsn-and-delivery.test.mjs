import test from 'node:test';
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
const require=createRequire(import.meta.url);
import {readFileSync} from 'node:fs';
import {categoryIconKey, categoryTint} from '../src/lib/category-icon-core.ts';

const read = p => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/064_lot_hsn_and_invoice_delivery.sql');

/* The behaviour below was exercised against PostgreSQL 16 during Master 36 verification:
   a stocked product carries no flag; selling out raises it; receiving more stock does NOT
   clear it; confirming does; a malformed HSN is refused. These assertions pin the shape. */

test('HSN belongs to a lot: selling out forces the next lot to be classified again', () => {
  // Guarded with "if not exists" since Master 39, so the migration can be re-run after a
  // partial failure. The column and its default are what matter, not the literal spelling.
  assert.match(sql, /add column if not exists hsn_needs_confirmation boolean not null default false/);
  assert.match(sql, /create (?:or replace )?function public\.flag_hsn_on_stock_out\(\)/);
  assert.match(sql, /create trigger products_hsn_on_stock_out before update of stock on public\.products/);
  // The flag is raised on the transition to zero, not on every write.
  assert.match(sql, /coalesce\(old\.stock, 0\) > 0 and coalesce\(new\.stock, 0\) <= 0/);
  // Nothing clears it except an explicit confirmation.
  assert.match(sql, /hsn_needs_confirmation = false, hsn_confirmed_at = now\(\)/);
  assert.match(sql, /create (?:or replace )?function public\.confirm_lot_hsn/);
  assert.match(sql, /An HSN code is 4 to 8 digits/);
});

test('sending an invoice and collecting one are recorded separately', () => {
  assert.match(sql, /create table if not exists public\.invoice_deliveries/);
  for (const column of ['emailed_at', 'email_attempts', 'first_downloaded_at', 'last_downloaded_at', 'download_count'])
    assert.ok(sql.includes(column), `${column} must be recorded`);
  assert.match(sql, /create (?:or replace )?function public\.record_invoice_download/);
  assert.match(sql, /create (?:or replace )?function public\.record_invoice_email/);
  // A repeat download extends the count without losing the first collection time.
  assert.match(sql, /first_downloaded_at = coalesce\(invoice_deliveries\.first_downloaded_at, now\(\)\)/);
  assert.match(sql, /download_count = invoice_deliveries\.download_count \+ 1/);
});

test('the migration is additive and owner-scoped', () => {
  assert.match(sql, /^begin;/);
  assert.match(sql, /commit;\s*$/);
  assert.doesNotMatch(sql, /drop (table|column|function)/i);
  assert.match(sql, /revoke all on public\.invoice_deliveries from anon, authenticated/);
  assert.match(sql, /grant execute on function public\.confirm_lot_hsn\(uuid,uuid,text,integer\)/);
});

test('a customer download is recorded without being able to block the download', () => {
  const route = read('src/app/api/customer/invoice/[id]/route.ts');
  assert.match(route, /record_invoice_download/);
  // Recording must never stop the customer getting their invoice.
  assert.match(route, /try\{await db\(\)\.rpc\('record_invoice_download',\{oid:id\}\)\}catch\{\}/);
  // Access is still proven before the document is served.
  assert.ok(route.indexOf('accessibleOrder') < route.indexOf('record_invoice_download'));
});

test('every category resolves to a drawn icon, never a single shared glyph', () => {
  const cases = [
    ['Drilling and demolition', 'drill'], ['Grinding', 'grinder'], ['Cutting', 'cutting'],
    ['Fastening', 'fastening'], ['Automotive', 'automotive'], ['Finishing', 'sanding'],
    ['Painting and heat tools', 'painting'], ['Cleaning', 'cleaning'],
    ['Woodworking', 'woodworking'], ['Pneumatic', 'pneumatic'], ['Welding', 'welding'],
    ['Measuring instruments', 'measuring'], ['Safety equipment', 'safety'],
    ['Abrasives', 'abrasive'], ['Hardware', 'hardware'],
  ];
  for (const [name, expected] of cases)
    assert.equal(categoryIconKey(name), expected, name);

  // A category nobody anticipated still gets a sensible icon rather than nothing.
  assert.equal(categoryIconKey('Garden equipment'), 'toolbox');
  // The slug carries the signal when the display name does not.
  assert.equal(categoryIconKey('Specials', 'angle-grinder-spares'), 'grinder');
  // Every key has a tint.
  for (const [, key] of cases) assert.match(categoryTint(key), /^#[0-9a-f]{6}$/);
});

test('the storefront no longer falls back to one gear for every tile', () => {
  const marketplace = read('src/app/marketplace.tsx');
  assert.match(marketplace, /<CategoryIcon name=\{c\.name\} slug=\{c\.slug\}\/>/);
  assert.doesNotMatch(marketplace, /<span aria-hidden="true">⚙<\/span>/);
  // Model cards show the tool type rather than one cube for all 169.
  for (const file of ['src/app/reference-preview.tsx', 'src/app/reference-catalogue/page.tsx'])
    assert.match(read(file), /<CategoryIcon name=/, `${file} must show a tool icon`);
});

test('migrations 063 and 064 can be re-run after a partial failure', () => {
 /* A real deploy stopped at 063 with Postgres 42701 (duplicate_column), because the column it
    added already existed. Everything these two migrations create is now guarded, so a second
    run after any partial failure is safe. Migrations 001 to 062 are deliberately NOT changed:
    their checksums are recorded on live databases, and editing one would block every later run. */
 const fs=require('node:fs');
 for(const name of ['063_commercial_commissioning','064_lot_hsn_and_invoice_delivery']){
  const sql=fs.readFileSync('supabase/migrations/'+name+'.sql','utf8');
  for(const [i,line] of sql.split('\n').entries()){
   const t=line.trim();
   if(!/^(create|alter)\b/i.test(t))continue;
   if(/if not exists|if exists|or replace|enable row level security/i.test(t))continue;
   if(/^alter table [a-z_.]+$/i.test(t))continue;              // column guards are on the lines below
   if(/^create trigger/i.test(t)){
    assert.match(sql.split('\n')[i-1]??'',/drop trigger if exists/i,
     name+' line '+(i+1)+': a trigger needs a preceding "drop trigger if exists"');
    continue;
   }
   assert.fail(name+' line '+(i+1)+' is not re-runnable: '+t.slice(0,90));
  }
 }
});
