/* The Excel round-trip for commercial commissioning.

   The owner exports the drafts, fills in prices, HSN codes and GST rates in Excel, and imports
   the same sheet back. Rules:

   - Nothing is invented. A blank cell means "not supplied yet" and leaves the stored value alone;
     it never becomes a zero price or a guessed tax rate.
   - A row whose SKU is not in the catalogue is reported, never created, so a typo cannot quietly
     add a product.
   - Money is entered in rupees, because that is what a person types, and converted to paise once,
     here, so the sheet and the database cannot drift.

   Pure: no database, no filesystem. */

export const SHEET_COLUMNS = [
  'SKU', 'Product name', 'Brand', 'Model', 'Category', 'Subcategory',
  'HSN', 'GST %', 'MRP (INR)', 'Selling price (INR)', 'Stock on hand', 'Status',
] as const;

export type DraftRow = {
  sku: string; name: string; brand?: string | null; model_number?: string | null;
  category?: string | null; subcategory?: string | null;
  hsn?: string | null; gst_bps?: number | null;
  reference_mrp_paise?: number | null; price_paise?: number | null; stock?: number | null;
};

const rupees = (paise: number | null | undefined) =>
  paise === null || paise === undefined ? '' : (Number(paise) / 100).toFixed(2);

/* Excel treats a leading =, +, - or @ as a formula. Prefixing makes the cell inert. */
const cell = (value: unknown) => {
  const text = String(value ?? '');
  const safe = /^[=+\-@\t\r]/.test(text) ? "'" + text : text;
  return /[",\n\r]/.test(safe) ? '"' + safe.replaceAll('"', '""') + '"' : safe;
};

/* What is still missing before this draft could be published, in the owner's words. */
export function draftStatus(row: DraftRow): string {
  const missing: string[] = [];
  if (!(Number(row.price_paise) > 0)) missing.push('selling price');
  if (!/^[0-9]{4,8}$/.test(String(row.hsn ?? ''))) missing.push('HSN');
  if (!(Number(row.gst_bps) > 0)) missing.push('GST rate');
  if (!(Number(row.stock) > 0)) missing.push('stock');
  return missing.length ? 'Needs ' + missing.join(', ') : 'Ready to publish';
}

export function sheetCsv(rows: DraftRow[]): string {
  const lines = [SHEET_COLUMNS.join(',')];
  for (const row of rows) {
    lines.push([
      row.sku, row.name, row.brand ?? '', row.model_number ?? '',
      row.category ?? '', row.subcategory ?? '',
      row.hsn ?? '',
      row.gst_bps === null || row.gst_bps === undefined || row.gst_bps === 0 ? '' : String(row.gst_bps / 100),
      rupees(row.reference_mrp_paise),
      Number(row.price_paise) > 0 ? rupees(row.price_paise) : '',
      row.stock ?? 0,
      draftStatus(row),
    ].map(cell).join(','));
  }
  // A BOM so Excel opens it as UTF-8 rather than mangling accented characters.
  return '\uFEFF' + lines.join('\r\n') + '\r\n';
}

/* RFC-4180 reader: quoted fields, doubled quotes, CRLF, optional BOM. */
export function parseCsv(text: string): string[][] {
  const source = text.replace(/^\uFEFF/, '');
  const rows: string[][] = [];
  let field = '', row: string[] = [], quoted = false;
  for (let i = 0; i < source.length; i++) {
    const ch = source[i];
    if (quoted) {
      if (ch === '"') {
        if (source[i + 1] === '"') {field += '"'; i++;} else quoted = false;
      } else field += ch;
      continue;
    }
    if (ch === '"') {quoted = true; continue;}
    if (ch === ',') {row.push(field); field = ''; continue;}
    if (ch === '\n') {row.push(field); rows.push(row); row = []; field = ''; continue;}
    if (ch === '\r') continue;
    field += ch;
  }
  if(quoted)throw Error('Unclosed CSV field');
  if (field.length || row.length) {row.push(field); rows.push(row);}
  return rows.filter(r => r.some(v => v.trim() !== ''));
}

export type SheetIssue = {row: number; sku: string; message: string};
export type SheetImport = {
  updates: Record<string, string | number>[];
  issues: SheetIssue[];
  skipped: number;
};

const ACCEPTED_GST = [0, 0.5, 3, 5, 12, 18, 28];

/* Rupees as a person types them: "1,234.50", "₹1234.5", " 1234 ". Returns null for a blank cell
   and throws for anything that is not a number, rather than silently reading it as zero. */
export function rupeesToPaise(value: string): number | null {
  const text = String(value ?? '').replace(/[₹,\s]/g, '').replace(/^'/, '');
  if (!text) return null;
  if (!/^\d+(\.\d{1,2})?$/.test(text)) throw new Error(`"${value}" is not an amount`);
  return Math.round(Number(text) * 100);
}

export function readSheet(text: string): SheetImport {
  const rows = parseCsv(text);
  const updates: Record<string, string | number>[] = [];
  const issues: SheetIssue[] = [];
  let skipped = 0;

  if (!rows.length) return {updates, issues: [{row: 0, sku: '', message: 'The file is empty'}], skipped};

  const header = rows[0].map(h => h.trim().toLowerCase());
  const at = (name: string) => header.indexOf(name.toLowerCase());
  const columns = {
    sku: at('SKU'), name: at('Product name'), brand: at('Brand'), model: at('Model'),
    category: at('Category'), subcategory: at('Subcategory'), hsn: at('HSN'),
    gst: at('GST %'), mrp: at('MRP (INR)'), price: at('Selling price (INR)'),
  };
  if (columns.sku < 0)
    return {updates, issues: [{row: 1, sku: '', message: 'No "SKU" column. Export the sheet again and fill that copy.'}], skipped};

  const get = (row: string[], index: number) => index < 0 ? '' : String(row[index] ?? '').trim().replace(/^'/, '');

  const seen=new Set<string>();
  rows.slice(1).forEach((row, i) => {
    const line = i + 2;                                   // 1-based, after the header
    const sku = get(row, columns.sku).toUpperCase();
    if (!sku) {skipped++; return;}

    const update: Record<string, string | number> = {sku};
    const fail = (message: string) => issues.push({row: line, sku, message});

    if(seen.has(sku)){fail('Duplicate SKU. Keep one row per model.');return;}
    seen.add(sku);
    if(row.length>header.length){fail('Extra columns. Check amounts with commas.');return;}
    const hsn = get(row, columns.hsn);
    if (hsn) {
      if (/^[0-9]{4,8}$/.test(hsn)) update.hsn = hsn;
      else fail(`HSN "${hsn}" is not 4 to 8 digits`);
    }

    const gst = get(row, columns.gst).replace('%', '');
    if (gst) {
      const percent = Number(gst);
      if (!Number.isFinite(percent)) fail(`GST "${gst}" is not a number`);
      else if (!ACCEPTED_GST.includes(percent)) fail(`GST ${percent}% is not a standard rate`);
      else update.gst_bps = Math.round(percent * 100);
    }

    for (const [key, column] of [['price_paise', columns.price], ['mrp_paise', columns.mrp]] as const) {
      const raw = get(row, column);
      if (!raw) continue;
      try {
        const paise = rupeesToPaise(raw);
        if (paise !== null) update[key] = paise;
      } catch (error) {fail(error instanceof Error ? error.message : String(error));}
    }

    if (typeof update.price_paise === 'number' && typeof update.mrp_paise === 'number'
        && update.price_paise > update.mrp_paise) fail('Selling price is above MRP');

    for (const [key, column] of [['name', columns.name], ['brand', columns.brand],
      ['model_number', columns.model], ['category', columns.category],
      ['subcategory', columns.subcategory]] as const) {
      const text = get(row, column);
      if (text) update[key] = text;
    }

    // Only the SKU means nothing was filled in on this row.
    if (Object.keys(update).length === 1) {skipped++; return;}
    updates.push(update);
  });

  return {updates, issues, skipped};
}
