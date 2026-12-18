import {PDFDocument, StandardFonts, rgb, type PDFPage, type PDFFont, type PDFImage} from 'pdf-lib';
import {readFile} from 'node:fs/promises';
import {join} from 'node:path';
import {invoiceDocument, rupees, type InvoiceDocument, type InvoiceRow} from './invoice-document-core.ts';

/* The branded A4 GST invoice.

   It renders exactly what the immutable invoice snapshot holds — no figure here is recomputed and
   no missing field is substituted. If the seller never recorded a GSTIN, the invoice shows that
   it is absent rather than inventing one.

   The previous renderer emitted the same facts as a flat list of text lines. This lays them out:
   a brand header, seller and buyer blocks, a line table with HSN and per-line GST, a totals block,
   the amount in words, and the payment reference. */

const A4: [number, number] = [595.28, 841.89];
const NAVY = rgb(0.04, 0.11, 0.2);
const RED = rgb(0.75, 0.1, 0.2);
const INK = rgb(0.09, 0.14, 0.22);
const MUTED = rgb(0.36, 0.4, 0.47);
const RULE = rgb(0.82, 0.86, 0.9);
const BAND = rgb(0.95, 0.97, 0.98);

const MARGIN = 38;
const RIGHT = A4[0] - MARGIN;

type Ctx = {pdf: PDFDocument; page: PDFPage; y: number; font: PDFFont; bold: PDFFont; logo: PDFImage | null; doc: InvoiceDocument};

/* pdf-lib's standard fonts are WinAnsi; the rupee sign is not in that set. Amounts are therefore
   labelled INR, which is also what the text invoice has always done. */
const clean = (value: string, font: PDFFont) => {
  const text = String(value ?? '').replace(/\r\n?/g, ' ').replace(/[\t\u00a0\u202f]/g, ' ');
  try {font.encodeText(text); return text;}
  catch {return text.replace(/[^\x20-\x7E]/g, '?');}
};

function text(ctx: Ctx, value: string, x: number, y: number, opts: {size?: number; bold?: boolean; color?: ReturnType<typeof rgb>; maxWidth?: number} = {}) {
  const size = opts.size ?? 9;
  const font = opts.bold ? ctx.bold : ctx.font;
  let out = clean(value, font);
  if (opts.maxWidth) {
    while (out.length > 1 && font.widthOfTextAtSize(out, size) > opts.maxWidth) out = out.slice(0, -1);
    if (out !== clean(value, font) && out.length > 1) out = out.slice(0, -1) + '…';
  }
  ctx.page.drawText(out, {x, y, size, font, color: opts.color ?? INK});
  return font.widthOfTextAtSize(out, size);
}

function right(ctx: Ctx, value: string, x: number, y: number, opts: {size?: number; bold?: boolean; color?: ReturnType<typeof rgb>} = {}) {
  const size = opts.size ?? 9;
  const font = opts.bold ? ctx.bold : ctx.font;
  const out = clean(value, font);
  ctx.page.drawText(out, {x: x - font.widthOfTextAtSize(out, size), y, size, font, color: opts.color ?? INK});
}

function wrap(ctx: Ctx, value: string, x: number, y: number, width: number, size = 8.5, lineHeight = 11): number {
  const words = clean(value, ctx.font).split(/\s+/).filter(Boolean);
  let line = '', used = 0;
  for (const word of words) {
    const next = line ? line + ' ' + word : word;
    if (ctx.font.widthOfTextAtSize(next, size) > width && line) {
      ctx.page.drawText(line, {x, y: y - used, size, font: ctx.font, color: INK});
      used += lineHeight; line = word;
    } else line = next;
  }
  if (line) {ctx.page.drawText(line, {x, y: y - used, size, font: ctx.font, color: INK}); used += lineHeight;}
  return used;
}

function newPage(ctx: Ctx) {
  ctx.page = ctx.pdf.addPage(A4);
  ctx.y = A4[1] - MARGIN;
}

function header(ctx: Ctx) {
  const {doc} = ctx;
  ctx.page.drawRectangle({x: 0, y: A4[1] - 96, width: A4[0], height: 96, color: NAVY});
  ctx.page.drawRectangle({x: 0, y: A4[1] - 100, width: A4[0], height: 4, color: RED});

  let x = MARGIN;
  if (ctx.logo) {
    const h = 46, w = (ctx.logo.width / ctx.logo.height) * h;
    ctx.page.drawRectangle({x: MARGIN - 4, y: A4[1] - 78, width: w + 8, height: h + 8, color: rgb(1, 1, 1)});
    ctx.page.drawImage(ctx.logo, {x: MARGIN, y: A4[1] - 74, width: w, height: h});
    x = MARGIN + w + 14;
  }
  ctx.page.drawText(clean(doc.seller.name, ctx.bold), {x, y: A4[1] - 40, size: 14, font: ctx.bold, color: rgb(1, 1, 1)});
  ctx.page.drawText(clean(doc.seller.address, ctx.font), {x, y: A4[1] - 55, size: 8, font: ctx.font, color: rgb(0.78, 0.85, 0.92)});
  const contact = [doc.seller.phone, doc.seller.email].filter(Boolean).join('  ·  ');
  if (contact) ctx.page.drawText(clean(contact, ctx.font), {x, y: A4[1] - 67, size: 8, font: ctx.font, color: rgb(0.78, 0.85, 0.92)});
  ctx.page.drawText(clean('GSTIN: ' + (doc.seller.gstin || 'not recorded'), ctx.bold), {x, y: A4[1] - 80, size: 8.5, font: ctx.bold, color: rgb(1, 1, 1)});

  ctx.page.drawText(doc.title, {x: RIGHT - ctx.bold.widthOfTextAtSize(doc.title, 15), y: A4[1] - 40, size: 15, font: ctx.bold, color: rgb(1, 1, 1)});
  ctx.y = A4[1] - 118;
}

function meta(ctx: Ctx) {
  const {doc} = ctx;
  const rows: [string, string][] = [
    ['Invoice number', doc.number],
    ['Invoice date', doc.issuedAt],
    ['Financial year', doc.financialYear],
    ['Order reference', doc.orderReference],
    ['Place of supply', doc.placeOfSupply],
  ];
  ctx.page.drawRectangle({x: MARGIN, y: ctx.y - 58, width: RIGHT - MARGIN, height: 62, color: BAND});
  let x = MARGIN + 10;
  const column = (RIGHT - MARGIN - 20) / 3;
  rows.forEach((row, i) => {
    const col = i % 3, line = Math.floor(i / 3);
    const cx = x + col * column, cy = ctx.y - 10 - line * 26;
    text(ctx, row[0].toUpperCase(), cx, cy, {size: 6.5, color: MUTED, bold: true});
    text(ctx, row[1], cx, cy - 11, {size: 9, bold: true, maxWidth: column - 8});
  });
  ctx.y -= 74;
}

function parties(ctx: Ctx) {
  const {doc} = ctx;
  const width = (RIGHT - MARGIN - 14) / 2;
  const top = ctx.y;
  const block = (party: typeof doc.billTo, label: string, x: number) => {
    text(ctx, label, x, top, {size: 6.5, bold: true, color: MUTED});
    text(ctx, party.name, x, top - 13, {size: 10, bold: true, maxWidth: width});
    let used = 13 + wrap(ctx, party.address, x, top - 26, width);
    if (party.gstin) {text(ctx, 'GSTIN: ' + party.gstin, x, top - 13 - used, {size: 8.5, bold: true}); used += 12;}
    const reach = [party.phone, party.email].filter(Boolean).join('  ·  ');
    if (reach) {text(ctx, reach, x, top - 13 - used, {size: 8, color: MUTED, maxWidth: width}); used += 12;}
    return used + 13;
  };
  const a = block(doc.billTo, doc.separateBilling ? 'BILLED TO' : 'BILLED AND SHIPPED TO', MARGIN);
  const b = doc.separateBilling ? block(doc.shipTo, 'SHIPPED TO', MARGIN + width + 14) : 0;
  ctx.y = top - Math.max(a, b) - 16;
}

/* Widths must sum to at most the printable width (A4 less both margins, 519pt), or the final
   column is clipped at the page edge. */
const COLUMNS = (intraState: boolean) => intraState
  ? [{k: 'desc', w: 148}, {k: 'hsn', w: 50}, {k: 'qty', w: 22}, {k: 'rate', w: 48}, {k: 'taxable', w: 56}, {k: 'gst', w: 28}, {k: 'cgst', w: 46}, {k: 'sgst', w: 46}, {k: 'amount', w: 56}]
  : [{k: 'desc', w: 176}, {k: 'hsn', w: 54}, {k: 'qty', w: 24}, {k: 'rate', w: 52}, {k: 'taxable', w: 60}, {k: 'gst', w: 30}, {k: 'igst', w: 52}, {k: 'amount', w: 56}];

const HEADINGS: Record<string, string> = {
  desc: 'Description', hsn: 'HSN/SAC', qty: 'Qty', rate: 'Rate', taxable: 'Taxable',
  gst: 'GST%', cgst: 'CGST', sgst: 'SGST', igst: 'IGST', amount: 'Amount',
};

function tableHead(ctx: Ctx) {
  const cols = COLUMNS(ctx.doc.intraState);
  ctx.page.drawRectangle({x: MARGIN, y: ctx.y - 15, width: RIGHT - MARGIN, height: 18, color: NAVY});
  let x = MARGIN + 6;
  for (const col of cols) {
    const label = HEADINGS[col.k];
    if (col.k === 'desc' || col.k === 'hsn') ctx.page.drawText(label, {x, y: ctx.y - 10, size: 7.5, font: ctx.bold, color: rgb(1, 1, 1)});
    else ctx.page.drawText(label, {x: x + col.w - ctx.bold.widthOfTextAtSize(label, 7.5), y: ctx.y - 10, size: 7.5, font: ctx.bold, color: rgb(1, 1, 1)});
    x += col.w;
  }
  ctx.y -= 22;
}

function tableRow(ctx: Ctx, row: InvoiceRow, index: number) {
  if (ctx.y < 190) {newPage(ctx); header(ctx); tableHead(ctx);}
  const cols = COLUMNS(ctx.doc.intraState);
  const height = row.warranty ? 36 : 24;
  if (index % 2 === 1) ctx.page.drawRectangle({x: MARGIN, y: ctx.y - height + 12, width: RIGHT - MARGIN, height, color: BAND});

  const values: Record<string, string> = {
    desc: row.description, hsn: row.hsn, qty: String(row.quantity),
    rate: rupees(row.unitPaise), taxable: rupees(row.taxablePaise), gst: row.gstPercent + '%',
    cgst: rupees(row.cgstPaise), sgst: rupees(row.sgstPaise), igst: rupees(row.igstPaise),
    amount: rupees(row.amountPaise),
  };
  let x = MARGIN + 6;
  for (const col of cols) {
    if (col.k === 'desc') text(ctx, values.desc, x, ctx.y, {size: 8.5, bold: true, maxWidth: col.w - 6});
    else if (col.k === 'hsn') text(ctx, values.hsn, x, ctx.y, {size: 8});
    else right(ctx, values[col.k], x + col.w, ctx.y, {size: 8});
    x += col.w;
  }
  const bits: string[] = [];
  if (row.sku && row.sku !== '\u2014') bits.push('SKU ' + row.sku);
  if (row.discountPaise > 0) bits.push('Discount INR ' + rupees(row.discountPaise));
  if (bits.length) text(ctx, bits.join('   \u00b7   '), MARGIN + 6, ctx.y - 10, {size: 7, color: MUTED, maxWidth: cols[0].w + cols[1].w});
  if(row.warranty)text(ctx,row.warranty,MARGIN+6,ctx.y-21,{size:7.5,color:INK,maxWidth:RIGHT-MARGIN-12});
  ctx.y -= height;
  ctx.page.drawLine({start: {x: MARGIN, y: ctx.y + 10}, end: {x: RIGHT, y: ctx.y + 10}, thickness: 0.4, color: RULE});
}

function totals(ctx: Ctx) {
  const {doc} = ctx;
  if (ctx.y < 210) {newPage(ctx); header(ctx);}
  const boxTop = ctx.y - 4;
  const left = MARGIN, width = RIGHT - MARGIN, half = width * 0.56;

  const rows: [string, string][] = [['Taxable value', 'INR ' + rupees(doc.totals.taxablePaise)]];
  if (doc.totals.discountPaise > 0)
    rows.push([doc.payment.couponCode ? `Discount (${doc.payment.couponCode})` : 'Discount', 'INR ' + rupees(doc.totals.discountPaise)]);
  if (doc.intraState) {
    rows.push(['CGST', 'INR ' + rupees(doc.totals.cgstPaise)]);
    rows.push(['SGST', 'INR ' + rupees(doc.totals.sgstPaise)]);
  } else rows.push(['IGST', 'INR ' + rupees(doc.totals.igstPaise)]);
  rows.push(['Total GST', 'INR ' + rupees(doc.totals.taxPaise)]);

  rows.forEach((row, i) => {
    const y = boxTop - 12 - i * 13;
    text(ctx, row[0], left + half, y, {size: 8.5, color: MUTED});
    right(ctx, row[1], RIGHT - 6, y, {size: 8.5});
  });

  const grandY = boxTop - 18 - rows.length * 13;
  ctx.page.drawRectangle({x: left + half - 8, y: grandY - 6, width: width - half + 8, height: 22, color: NAVY});
  text(ctx, 'GRAND TOTAL', left + half, grandY, {size: 9, bold: true, color: rgb(1, 1, 1)});
  right(ctx, 'INR ' + rupees(doc.totals.grandTotalPaise), RIGHT - 6, grandY, {size: 10, bold: true, color: rgb(1, 1, 1)});

  text(ctx, 'AMOUNT IN WORDS', left, boxTop - 12, {size: 6.5, bold: true, color: MUTED});
  const used = wrap(ctx, doc.amountInWords, left, boxTop - 25, half - 18, 8.5, 11);

  const payY = boxTop - 30 - used;
  text(ctx, 'PAYMENT', left, payY, {size: 6.5, bold: true, color: MUTED});
  text(ctx, `${doc.payment.method.toUpperCase()}  ·  ${doc.payment.status}`, left, payY - 12, {size: 8.5, bold: true});
  if (doc.payment.reference) text(ctx, 'Reference: ' + doc.payment.reference, left, payY - 23, {size: 7.5, color: MUTED, maxWidth: half - 18});

  ctx.y = Math.min(grandY, payY - 23) - 24;
}

function footer(ctx: Ctx) {
  if (ctx.y < 90) {newPage(ctx); header(ctx);}
  ctx.page.drawLine({start: {x: MARGIN, y: ctx.y + 8}, end: {x: RIGHT, y: ctx.y + 8}, thickness: 0.6, color: RULE});
  // The signatory block owns the right third; the thank-you wraps within the rest, so the two
  // cannot overlap however long the business name is.
  const signatory = 190;
  const used = wrap(ctx, ctx.doc.thankYou, MARGIN, ctx.y - 6, RIGHT - MARGIN - signatory - 16, 9, 12);
  right(ctx, 'For ' + ctx.doc.seller.name, RIGHT, ctx.y - 6, {size: 8, bold: true});
  right(ctx, 'Authorised signatory', RIGHT, ctx.y - 44, {size: 7.5, color: MUTED});
  ctx.page.drawLine({start: {x: RIGHT - signatory, y: ctx.y - 36}, end: {x: RIGHT, y: ctx.y - 36}, thickness: 0.4, color: RULE});
  text(ctx, 'This is a computer-generated invoice.', MARGIN, ctx.y - 14 - used, {size: 7.5, color: MUTED});
}

async function brandLogo(pdf: PDFDocument): Promise<PDFImage | null> {
  // Missing branding must never fail an invoice; the document simply renders without the mark.
  try {
    const bytes = await readFile(join(process.cwd(), 'public', 'branding', 'pratap-logo.jpg'));
    return await pdf.embedJpg(bytes);
  } catch {return null;}
}

export async function brandedInvoicePdf(
  invoice: unknown,
  contact: {phone?: string | null; email?: string | null} = {},
): Promise<Buffer> {
  const doc = invoiceDocument(invoice, contact);
  const pdf = await PDFDocument.create();
  const ctx: Ctx = {
    pdf, page: pdf.addPage(A4), y: A4[1] - MARGIN,
    font: await pdf.embedFont(StandardFonts.Helvetica),
    bold: await pdf.embedFont(StandardFonts.HelveticaBold),
    logo: await brandLogo(pdf),
    doc,
  };
  pdf.setTitle(`${doc.title} ${doc.number}`);
  pdf.setSubject(`GST invoice for order ${doc.orderReference}`);

  header(ctx);
  meta(ctx);
  parties(ctx);
  tableHead(ctx);
  doc.rows.forEach((row, i) => tableRow(ctx, row, i));
  totals(ctx);
  footer(ctx);

  return Buffer.from(await pdf.save());
}
