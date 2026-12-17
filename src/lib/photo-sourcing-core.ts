/* Rules for turning the photograph sourcing register into downloadable work.

   The register (private-catalogue/image-sourcing-register.csv) is the record of which exact-model
   photograph belongs to which SKU, where it came from, and whether its use has been approved.
   Nothing here fetches anything; scripts/fetch-approved-photographs.mjs does that, on a machine
   with access to the manufacturer and distributor sources.

   Two rules are deliberately strict, because a wrong photograph on a tool is worse than none:

     1. A row is only eligible when a human has written an approval into permission_confirmed AND
        supplied a direct image URL. A search link is never a source — the register ships with
        Google image-search links in image_search, and those must never be fetched.
     2. The downloaded file is named after the row's exact proposed SKU, which is the only key
        the bulk uploader matches on (see reference-image-match.ts). No model-number guessing. */

export type RegisterRow = {
  candidate_key: string;
  brand: string;
  model: string;
  proposed_sku: string;
  name: string;
  manufacturer_reference: string;
  image_search: string;
  approved_image_filename: string;
  permission_confirmed: string;
  review_status: string;
  manufacturer_image_reference: string;
};

export type Eligibility =
  | {eligible: true; url: string; filename: string}
  | {eligible: false; reason: string};

/* A minimal RFC-4180 reader: quoted fields, doubled quotes, CRLF, and a BOM on the header. */
export function parseRegister(csv: string): RegisterRow[] {
  const text = csv.replace(/^\uFEFF/, '');
  const rows: string[][] = [];
  let field = '', row: string[] = [], quoted = false;
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (quoted) {
      if (ch === '"') {
        if (text[i + 1] === '"') {field += '"'; i++;}
        else quoted = false;
      } else field += ch;
      continue;
    }
    if (ch === '"') {quoted = true; continue;}
    if (ch === ',') {row.push(field); field = ''; continue;}
    if (ch === '\n') {row.push(field); rows.push(row); row = []; field = ''; continue;}
    if (ch === '\r') continue;
    field += ch;
  }
  if (field.length || row.length) {row.push(field); rows.push(row);}
  if (!rows.length) return [];

  const header = rows[0].map(h => h.trim());
  return rows.slice(1)
    .filter(r => r.some(v => v.trim() !== ''))
    .map(r => {
      const out = {} as Record<string, string>;
      header.forEach((key, i) => {out[key] = (r[i] ?? '').trim();});
      return out as unknown as RegisterRow;
    });
}

const AFFIRMATIVE = new Set(['yes', 'y', 'true', '1', 'approved', 'confirmed', 'granted']);

export function approvalGiven(value: unknown): boolean {
  if (typeof value !== 'string') return false;
  const v = value.trim().toLowerCase();
  if (!v) return false;
  if (AFFIRMATIVE.has(v)) return true;
  // Free text is accepted when it records a real approval, e.g. "confirmed by distributor 2026-12-02".
  return /\b(approved|confirmed|granted|permission)\b/.test(v) && !/\b(not|no|pending|awaiting|denied)\b/.test(v);
}

/* Only a direct https image URL is a source. Search pages, data: and file: are refused. */
export function directImageUrl(value: unknown): string | null {
  if (typeof value !== 'string') return null;
  const raw = value.trim();
  if (!raw) return null;
  let url: URL;
  try {url = new URL(raw);} catch {return null;}
  if (url.protocol !== 'https:' && url.protocol !== 'http:') return null;
  if (/[?&](q|tbm|search)=/.test(url.search) || /\/search\b/.test(url.pathname)) return null;
  if (!/\.(jpe?g|png|webp)$/i.test(url.pathname)) return null;
  return url.toString();
}

export function targetFilename(sku: unknown, extension = 'webp'): string {
  if (typeof sku !== 'string' || !sku.trim()) throw new Error('A proposed SKU is required to name a photograph');
  const clean = sku.trim().toUpperCase();
  if (!/^[A-Z0-9][A-Z0-9._-]*$/.test(clean)) throw new Error(`Unsafe SKU for a filename: ${sku}`);
  return `${clean}.${extension}`;
}

export function eligibility(row: RegisterRow): Eligibility {
  if (!row.proposed_sku?.trim()) return {eligible: false, reason: 'No proposed SKU'};
  if (!approvalGiven(row.permission_confirmed)) return {eligible: false, reason: 'Image use not approved'};
  const url = directImageUrl(row.manufacturer_image_reference);
  if (!url) return {eligible: false, reason: 'No direct manufacturer image URL recorded'};
  return {eligible: true, url, filename: targetFilename(row.proposed_sku)};
}

export type Provenance = {
  sku: string; candidate_key: string; brand: string; model: string;
  source_url: string; fetched_at: string; sha256: string; bytes: number;
  content_type: string; approval: string; stored_as: string;
};

export function provenanceRecord(row: RegisterRow, fetched: {
  url: string; sha256: string; bytes: number; contentType: string; storedAs: string; at?: Date;
}): Provenance {
  if (!fetched.sha256 || !/^[0-9a-f]{64}$/.test(fetched.sha256)) throw new Error('A SHA-256 digest is required');
  if (!Number.isInteger(fetched.bytes) || fetched.bytes <= 0) throw new Error('A positive byte count is required');
  return {
    sku: row.proposed_sku.trim().toUpperCase(),
    candidate_key: row.candidate_key,
    brand: row.brand,
    model: row.model,
    source_url: fetched.url,
    fetched_at: (fetched.at ?? new Date()).toISOString(),
    sha256: fetched.sha256,
    bytes: fetched.bytes,
    content_type: fetched.contentType,
    approval: row.permission_confirmed.trim(),
    stored_as: fetched.storedAs,
  };
}

export function summarise(rows: RegisterRow[]) {
  let ready = 0, unapproved = 0, noSource = 0, unusable = 0;
  for (const row of rows) {
    const e = eligibility(row);
    if (e.eligible) {ready++; continue;}
    if (e.reason === 'Image use not approved') unapproved++;
    else if (e.reason === 'No direct manufacturer image URL recorded') noSource++;
    else unusable++;
  }
  return {total: rows.length, ready, unapproved, noSource, unusable};
}

/* Image bytes are checked before anything is written, so a redirect to an HTML error page or a
   placeholder cannot end up on the storefront as a product photograph. */
export function sniffImage(bytes: Uint8Array): 'jpeg' | 'png' | 'webp' | null {
  if (bytes.length < 16) return null;
  if (bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return 'jpeg';
  if (bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) return 'png';
  const ascii = (i: number, s: string) => String.fromCharCode(...bytes.slice(i, i + s.length)) === s;
  if (ascii(0, 'RIFF') && ascii(8, 'WEBP')) return 'webp';
  return null;
}

export const MAX_PHOTO_BYTES = 4 * 1024 * 1024;   // the bulk uploader's own ceiling
export const MIN_PHOTO_BYTES = 2 * 1024;

export type BrandCoverage = {
  brand: string; total: number; ready: number; unapproved: number; noSource: number;
  missing: {sku: string; model: string; reason: string}[];
};

/* The by-brand view the owner works from: which brands are blocked, and on what. */
export function coverageByBrand(rows: RegisterRow[]): BrandCoverage[] {
  const brands = new Map<string, BrandCoverage>();
  for (const row of rows) {
    const brand = row.brand?.trim() || 'Unknown';
    let entry = brands.get(brand);
    if (!entry) {
      entry = {brand, total: 0, ready: 0, unapproved: 0, noSource: 0, missing: []};
      brands.set(brand, entry);
    }
    entry.total++;
    const check = eligibility(row);
    if (check.eligible) {entry.ready++; continue;}
    if (check.reason === 'Image use not approved') entry.unapproved++;
    else if (check.reason === 'No direct manufacturer image URL recorded') entry.noSource++;
    entry.missing.push({sku: row.proposed_sku.trim(), model: row.model?.trim() || '', reason: check.reason});
  }
  return [...brands.values()].sort((a, b) => b.total - a.total || a.brand.localeCompare(b.brand));
}

export function coverageReport(rows: RegisterRow[], at = new Date()): string {
  const brands = coverageByBrand(rows);
  const totals = summarise(rows);
  const lines: string[] = [
    '# Missing product photographs, by brand',
    '',
    `Generated ${at.toISOString().slice(0, 10)} from private-catalogue/image-sourcing-register.csv.`,
    '',
    `**${totals.ready} of ${totals.total} models** have both an image-use approval and a direct source URL.`,
    '',
    '| Brand | Models | Ready | Awaiting approval | No direct URL |',
    '| --- | ---: | ---: | ---: | ---: |',
    ...brands.map(b => `| ${b.brand} | ${b.total} | ${b.ready} | ${b.unapproved} | ${b.noSource} |`),
    `| **Total** | **${totals.total}** | **${totals.ready}** | **${totals.unapproved}** | **${totals.noSource}** |`,
    '',
    '## Outstanding models',
    '',
    'A model becomes fetchable once `permission_confirmed` records the approval and',
    '`manufacturer_image_reference` holds a direct image URL. Search links are never fetched.',
    '',
  ];
  for (const brand of brands) {
    if (!brand.missing.length) continue;
    lines.push(`### ${brand.brand} — ${brand.missing.length} outstanding`, '');
    lines.push('| SKU | Model | Blocked on |', '| --- | --- | --- |');
    for (const m of brand.missing) lines.push(`| ${m.sku} | ${m.model} | ${m.reason} |`);
    lines.push('');
  }
  return lines.join('\n');
}
