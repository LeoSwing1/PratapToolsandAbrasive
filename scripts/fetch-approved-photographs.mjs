#!/usr/bin/env node
/* Fetch the exact-model photographs that have been approved for use, and prepare them for the
   existing bulk uploader.
 *
 * This runs on a machine with access to the manufacturer and distributor sources — it cannot run
 * in a sandbox without outbound access to those hosts, which is why it ships as a script rather
 * than as something already executed.
 *
 * It only touches rows of private-catalogue/image-sourcing-register.csv where BOTH:
 *   - permission_confirmed records a real approval, and
 *   - manufacturer_image_reference is a direct image URL (not a search link).
 * Everything else is reported as outstanding and left alone. No model-number guessing, no
 * substitutions, no placeholder images.
 *
 *   node scripts/fetch-approved-photographs.mjs            report only, fetches nothing
 *   node scripts/fetch-approved-photographs.mjs --fetch    download approved rows
 *   node scripts/fetch-approved-photographs.mjs --fetch --force   re-download existing files
 *
 * Output: private-catalogue/approved-photographs/<PROPOSED-SKU>.webp  (or .jpg/.png if sharp is
 * unavailable), plus provenance.jsonl recording source URL, SHA-256, size and the approval text.
 * Upload that folder with the bulk photograph uploader in the admin reference catalogue.
 */
import {createHash} from 'node:crypto';
import {readFileSync, writeFileSync, mkdirSync, existsSync, appendFileSync, readdirSync} from 'node:fs';
import {join, dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {
  parseRegister, eligibility, provenanceRecord, summarise, sniffImage,
  MAX_PHOTO_BYTES, MIN_PHOTO_BYTES, coverageReport, coverageByBrand,
} from '../src/lib/photo-sourcing-core.ts';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const REGISTER = join(root, 'private-catalogue', 'image-sourcing-register.csv');
const OUT = join(root, 'private-catalogue', 'approved-photographs');
const PROVENANCE = join(OUT, 'provenance.jsonl');

const args = new Set(process.argv.slice(2));
const fetching = args.has('--fetch');
const force = args.has('--force');

if (!existsSync(REGISTER)) {
  console.error(`Sourcing register not found at ${REGISTER}`);
  process.exit(1);
}

const rows = parseRegister(readFileSync(REGISTER, 'utf8'));
const stats = summarise(rows);

console.log(`Photograph sourcing register: ${stats.total} models`);
console.log(`  approved with a direct source : ${stats.ready}`);
console.log(`  awaiting image-use approval   : ${stats.unapproved}`);
console.log(`  approved but no direct URL    : ${stats.noSource}`);
if (stats.unusable) console.log(`  unusable rows (no SKU)        : ${stats.unusable}`);

const reportPath = join(root, 'private-catalogue', 'MISSING_PHOTOGRAPHS_BY_BRAND.md');
writeFileSync(reportPath, coverageReport(rows));
console.log('\nBy brand:');
for (const b of coverageByBrand(rows))
  console.log(`  ${b.brand.padEnd(12)} ${String(b.ready).padStart(3)} ready / ${String(b.total).padStart(3)} models`);
console.log(`\nReport written: ${reportPath}`);

if (!fetching) {
  console.log('\nReport only. Re-run with --fetch to download the approved rows.');
  console.log('To approve a model: fill permission_confirmed and put the direct image URL in');
  console.log('manufacturer_image_reference, then re-run. Search links are never fetched.');
  process.exit(0);
}

if (!stats.ready) {
  console.log('\nNothing to fetch: no row carries both an approval and a direct image URL.');
  process.exit(0);
}

mkdirSync(OUT, {recursive: true});

let sharp = null;
try {
  ({default: sharp} = await import('sharp'));
} catch {
  console.log('\nsharp is not installed, so files are saved in their original format.');
  console.log('Install it for WebP conversion:  npm install --no-save sharp');
}

let fetched = 0, skipped = 0, failed = 0;

for (const row of rows) {
  const check = eligibility(row);
  if (!check.eligible) continue;

  const sku = row.proposed_sku.trim().toUpperCase();
  const existing = readdirSync(OUT).find(f => f.replace(/\.[^.]+$/, '').toUpperCase() === sku);
  if (existing && !force) {
    skipped++;
    continue;
  }

  try {
    const response = await fetch(check.url, {
      redirect: 'follow',
      headers: {'user-agent': 'NEW-PRATAP-TOOL-ABRASIVE/catalogue-intake'},
    });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);

    const bytes = new Uint8Array(await response.arrayBuffer());
    if (bytes.length < MIN_PHOTO_BYTES) throw new Error(`too small (${bytes.length} bytes)`);
    if (bytes.length > MAX_PHOTO_BYTES) throw new Error(`over the ${MAX_PHOTO_BYTES} byte uploader limit`);

    const kind = sniffImage(bytes);
    if (!kind) throw new Error('response was not a JPEG, PNG or WebP image');

    let out = bytes, ext = kind === 'jpeg' ? 'jpg' : kind;
    if (sharp) {
      out = new Uint8Array(await sharp(Buffer.from(bytes)).webp({quality: 82}).toBuffer());
      ext = 'webp';
      if (out.length > MAX_PHOTO_BYTES) throw new Error('converted file still exceeds the uploader limit');
    }

    const filename = `${sku}.${ext}`;
    writeFileSync(join(OUT, filename), out);
    appendFileSync(PROVENANCE, JSON.stringify(provenanceRecord(row, {
      url: check.url,
      sha256: createHash('sha256').update(bytes).digest('hex'),
      bytes: bytes.length,
      contentType: response.headers.get('content-type') || kind,
      storedAs: filename,
    })) + '\n');

    fetched++;
    console.log(`  fetched ${filename}  <-  ${check.url}`);
  } catch (error) {
    failed++;
    console.error(`  FAILED  ${sku}: ${error instanceof Error ? error.message : error}`);
  }
}

console.log(`\nfetched ${fetched}, already present ${skipped}, failed ${failed}`);
console.log(`Files: ${OUT}`);
console.log(`Provenance: ${PROVENANCE}`);
console.log('\nNext: admin -> reference catalogue -> bulk photograph upload, and drop that folder in.');
console.log('Filenames are the exact proposed SKU, which is the only key the uploader matches on.');
if (stats.unapproved || stats.noSource) {
  console.log(`\nStill outstanding: ${stats.unapproved} awaiting approval, ${stats.noSource} without a direct URL.`);
}
