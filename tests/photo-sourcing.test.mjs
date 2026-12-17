import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {
  parseRegister, approvalGiven, directImageUrl, targetFilename,
  eligibility, provenanceRecord, summarise, sniffImage, MAX_PHOTO_BYTES,
} from '../src/lib/photo-sourcing-core.ts';

const HEADER = 'candidate_key,brand,model,proposed_sku,name,manufacturer_reference,image_search,approved_image_filename,permission_confirmed,review_status,manufacturer_image_reference';
const row = (over = {}) => ({
  candidate_key: 'Bosch|GSB 501', brand: 'Bosch', model: 'GSB 501', proposed_sku: 'PT-BOSCH-GSB501',
  name: 'Impact drill', manufacturer_reference: 'https://example.invalid/p', image_search: '',
  approved_image_filename: '', permission_confirmed: 'yes', review_status: '',
  manufacturer_image_reference: 'https://cdn.example.invalid/gsb501.jpg', ...over,
});

test('register parsing handles a BOM, quoted fields and blank lines', () => {
  const csv = '\uFEFF' + HEADER + '\r\n' +
    'Bosch|GSB 501,Bosch,GSB 501,PT-BOSCH-GSB501,"Impact drill, 500W",https://a.invalid,,,yes,,https://cdn.a.invalid/x.jpg\r\n' +
    '\r\n' +
    'Makita|M0801B,Makita,M0801B,PT-MAKITA-M0801B,"Hammer ""drill""",https://b.invalid,,,,,\r\n';
  const rows = parseRegister(csv);
  assert.equal(rows.length, 2);
  assert.equal(rows[0].name, 'Impact drill, 500W');
  assert.equal(rows[0].proposed_sku, 'PT-BOSCH-GSB501');
  assert.equal(rows[1].name, 'Hammer "drill"');
  assert.equal(rows[1].permission_confirmed, '');
});

test('the shipped register parses and every row carries a SKU', () => {
  const rows = parseRegister(readFileSync(new URL('../private-catalogue/image-sourcing-register.csv', import.meta.url), 'utf8'));
  assert.ok(rows.length >= 169, `expected the full catalogue, got ${rows.length}`);
  for (const r of rows) assert.ok(r.proposed_sku.trim(), `missing SKU for ${r.candidate_key}`);
});

test('approval must be recorded, and hedged or negative text is not approval', () => {
  for (const ok of ['yes', 'YES', 'true', 'confirmed', 'Permission granted by distributor 2026-12-02'])
    assert.equal(approvalGiven(ok), true, ok);
  for (const no of ['', '  ', 'no', 'pending', 'awaiting permission', 'not approved', 'permission denied', undefined, null, 1])
    assert.equal(approvalGiven(no), false, String(no));
});

test('only a direct image URL is a source; search links and other schemes are refused', () => {
  assert.equal(directImageUrl('https://cdn.example.invalid/a/b/GSB501.jpg'), 'https://cdn.example.invalid/a/b/GSB501.jpg');
  assert.equal(directImageUrl('https://cdn.example.invalid/x.WEBP'), 'https://cdn.example.invalid/x.WEBP');
  for (const bad of [
    'https://www.google.com/search?tbm=isch&q=Makita%20M0801B',   // the register ships these
    'https://example.invalid/search/photos/drill.jpg',
    'https://example.invalid/product/gsb501',                      // a product page, not an image
    'data:image/png;base64,AAAA',
    'file:///etc/passwd',
    'ftp://example.invalid/x.jpg',
    '', '   ', null, 42,
  ]) assert.equal(directImageUrl(bad), null, String(bad));
});

test('a photograph is named by its exact SKU, and unsafe SKUs are refused', () => {
  assert.equal(targetFilename('PT-BOSCH-GSB501'), 'PT-BOSCH-GSB501.webp');
  assert.equal(targetFilename(' pt-makita-m0801b '), 'PT-MAKITA-M0801B.webp');
  assert.equal(targetFilename('PT-X', 'jpg'), 'PT-X.jpg');
  for (const bad of ['', '   ', '../../etc/passwd', 'PT BOSCH/501', 'PT;rm -rf', null, 7])
    assert.throws(() => targetFilename(bad), `expected a throw for ${String(bad)}`);
});

test('eligibility requires both an approval and a direct source', () => {
  assert.deepEqual(eligibility(row()), {eligible: true, url: 'https://cdn.example.invalid/gsb501.jpg', filename: 'PT-BOSCH-GSB501.webp'});
  assert.deepEqual(eligibility(row({permission_confirmed: ''})), {eligible: false, reason: 'Image use not approved'});
  assert.deepEqual(eligibility(row({permission_confirmed: 'pending'})), {eligible: false, reason: 'Image use not approved'});
  assert.deepEqual(eligibility(row({manufacturer_image_reference: ''})), {eligible: false, reason: 'No direct manufacturer image URL recorded'});
  assert.deepEqual(
    eligibility(row({manufacturer_image_reference: 'https://www.google.com/search?tbm=isch&q=x'})),
    {eligible: false, reason: 'No direct manufacturer image URL recorded'});
  assert.deepEqual(eligibility(row({proposed_sku: ''})), {eligible: false, reason: 'No proposed SKU'});
});

test('provenance records the source, digest and approval, and rejects an unverified fetch', () => {
  const sha = 'a'.repeat(64);
  const rec = provenanceRecord(row(), {
    url: 'https://cdn.example.invalid/gsb501.jpg', sha256: sha, bytes: 40_000,
    contentType: 'image/jpeg', storedAs: 'PT-BOSCH-GSB501.webp', at: new Date('2026-12-17T00:00:00Z'),
  });
  assert.equal(rec.sku, 'PT-BOSCH-GSB501');
  assert.equal(rec.source_url, 'https://cdn.example.invalid/gsb501.jpg');
  assert.equal(rec.fetched_at, '2026-12-17T00:00:00.000Z');
  assert.equal(rec.approval, 'yes');
  assert.equal(rec.stored_as, 'PT-BOSCH-GSB501.webp');
  const base = {url: 'https://x.invalid/a.jpg', bytes: 10, contentType: 'image/jpeg', storedAs: 'A.webp'};
  assert.throws(() => provenanceRecord(row(), {...base, sha256: 'short'}));
  assert.throws(() => provenanceRecord(row(), {...base, sha256: sha, bytes: 0}));
});

test('the summary separates approved work from what is still blocked', () => {
  const s = summarise([
    row(),
    row({permission_confirmed: ''}),
    row({manufacturer_image_reference: ''}),
    row({proposed_sku: ''}),
  ]);
  assert.deepEqual(s, {total: 4, ready: 1, unapproved: 1, noSource: 1, unusable: 1});
});

test('downloaded bytes are sniffed, so an HTML error page never becomes a product photograph', () => {
  const jpeg = Uint8Array.from([0xff, 0xd8, 0xff, 0xe0, ...new Array(20).fill(0)]);
  const png = Uint8Array.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, ...new Array(20).fill(0)]);
  const webp = Uint8Array.from([...Buffer.from('RIFF'), 0, 0, 0, 0, ...Buffer.from('WEBPVP8 '), ...new Array(8).fill(0)]);
  assert.equal(sniffImage(jpeg), 'jpeg');
  assert.equal(sniffImage(png), 'png');
  assert.equal(sniffImage(webp), 'webp');
  assert.equal(sniffImage(Uint8Array.from(Buffer.from('<!DOCTYPE html><html><head><title>404'))), null);
  assert.equal(sniffImage(Uint8Array.from([1, 2, 3])), null);
});

test('the size ceiling matches what the bulk uploader accepts', () => {
  assert.equal(MAX_PHOTO_BYTES, 4 * 1024 * 1024);
  const uploader = readFileSync(new URL('../src/lib/reference-image-match.ts', import.meta.url), 'utf8');
  assert.match(uploader, /MAX_BYTES\s*=\s*4\s*\*\s*1024\s*\*\s*1024/);
});

test('coverage is reported per brand with the reason each model is blocked', async () => {
  const {coverageByBrand, coverageReport} = await import('../src/lib/photo-sourcing-core.ts');
  const rows = parseRegister(readFileSync(new URL('../private-catalogue/image-sourcing-register.csv', import.meta.url), 'utf8'));
  const brands = coverageByBrand(rows);
  const counts = Object.fromEntries(brands.map(b => [b.brand, b.total]));
  // The distributor's catalogue, as confirmed by the client.
  assert.deepEqual(counts, {Bosch: 45, Eastman: 33, Makita: 26, Endico: 22, Eibenstock: 22, Turtle: 13, Stellar: 8});
  assert.equal(brands.reduce((n, b) => n + b.total, 0), 169);
  for (const b of brands) assert.equal(b.ready + b.missing.length, b.total, b.brand);

  const report = coverageReport(rows, new Date('2026-12-17T00:00:00Z'));
  assert.match(report, /# Missing product photographs, by brand/);
  assert.match(report, /\| Bosch \| 45 \|/);
  assert.match(report, /\*\*169\*\*/);
});
