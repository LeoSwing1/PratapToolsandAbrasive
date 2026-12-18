/* The GST register: every issued invoice, summarised for filing.

   Figures come only from each invoice's immutable snapshot, so a historical rate or price is
   reported exactly as it was charged. Nothing is recomputed from today's catalogue, and an
   invoice that cannot be read is reported as unreadable rather than silently skipped — a missing
   row in a tax register is worse than a visible error.

   Pure: no database, no PDF, no environment. */

import {invoiceDocument, rupees, financialYear} from './invoice-document-core.ts';

export type RegisterRow = {
  number: string; issuedAt: string; financialYear: string; period: string;
  orderId: string; orderReference: string; customer: string; gstin: string | null;
  placeOfSupply: string; intraState: boolean;
  taxablePaise: number; cgstPaise: number; sgstPaise: number; igstPaise: number;
  taxPaise: number; totalPaise: number;
  paymentMethod: string; paymentStatus: string;
};

export type RegisterTotals = {
  invoices: number; taxablePaise: number; cgstPaise: number; sgstPaise: number;
  igstPaise: number; taxPaise: number; totalPaise: number;
};

/* Calendar month of supply, in IST, which is the period a GST return is filed for. */
export function returnPeriod(iso: string): string {
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) throw new Error('Invalid issue date');
  const ist = new Date(date.getTime() + 5.5 * 3600 * 1000);
  return `${ist.getUTCFullYear()}-${String(ist.getUTCMonth() + 1).padStart(2, '0')}`;
}

export function registerRow(invoice: any): RegisterRow {
  const doc = invoiceDocument(invoice);
  return {
    number: doc.number,
    issuedAt: new Date(invoice.issued_at).toISOString(),
    financialYear: doc.financialYear,
    period: returnPeriod(invoice.issued_at),
    orderId: doc.orderId,
    orderReference: doc.orderReference,
    customer: doc.billTo.name,
    gstin: doc.billTo.gstin,
    placeOfSupply: doc.placeOfSupply,
    intraState: doc.intraState,
    taxablePaise: doc.totals.taxablePaise,
    cgstPaise: doc.totals.cgstPaise,
    sgstPaise: doc.totals.sgstPaise,
    igstPaise: doc.totals.igstPaise,
    taxPaise: doc.totals.taxPaise,
    totalPaise: doc.totals.grandTotalPaise,
    paymentMethod: doc.payment.method,
    paymentStatus: doc.payment.status,
  };
}

export type RegisterResult = {rows: RegisterRow[]; totals: RegisterTotals; unreadable: string[]};

export function buildRegister(invoices: any[], filter: {period?: string; financialYear?: string} = {}): RegisterResult {
  const rows: RegisterRow[] = [];
  const unreadable: string[] = [];

  for (const invoice of invoices ?? []) {
    let row: RegisterRow;
    try {row = registerRow(invoice);}
    catch {unreadable.push(String(invoice?.number ?? invoice?.order_id ?? 'unknown')); continue;}
    if (filter.period && row.period !== filter.period) continue;
    if (filter.financialYear && row.financialYear !== filter.financialYear) continue;
    rows.push(row);
  }

  rows.sort((a, b) => a.issuedAt.localeCompare(b.issuedAt) || a.number.localeCompare(b.number));

  const totals = rows.reduce<RegisterTotals>((sum, row) => ({
    invoices: sum.invoices + 1,
    taxablePaise: sum.taxablePaise + row.taxablePaise,
    cgstPaise: sum.cgstPaise + row.cgstPaise,
    sgstPaise: sum.sgstPaise + row.sgstPaise,
    igstPaise: sum.igstPaise + row.igstPaise,
    taxPaise: sum.taxPaise + row.taxPaise,
    totalPaise: sum.totalPaise + row.totalPaise,
  }), {invoices: 0, taxablePaise: 0, cgstPaise: 0, sgstPaise: 0, igstPaise: 0, taxPaise: 0, totalPaise: 0});

  return {rows, totals, unreadable};
}

/* Periods present in the data, newest first, for the filter control. */
export function availablePeriods(invoices: any[]): string[] {
  const seen = new Set<string>();
  for (const invoice of invoices ?? []) {
    try {seen.add(returnPeriod(invoice.issued_at));} catch {/* unreadable rows are reported separately */}
  }
  return [...seen].sort().reverse();
}

export function availableYears(invoices: any[]): string[] {
  const seen = new Set<string>();
  for (const invoice of invoices ?? []) {
    try {seen.add(financialYear(invoice.issued_at));} catch {/* as above */}
  }
  return [...seen].sort().reverse();
}

const csvCell = (value: unknown) => {
  const text = String(value ?? '');
  // A leading =, +, - or @ is treated as a formula by spreadsheet software; prefix it so an
  // invoice number or customer name can never execute when the export is opened.
  const safe = /^[=+\-@\t\r]/.test(text) ? "'" + text : text;
  return /[",\n\r]/.test(safe) ? '"' + safe.replaceAll('"', '""') + '"' : safe;
};

export const REGISTER_COLUMNS = [
  'Invoice number', 'Invoice date', 'Financial year', 'Return period', 'Order reference',
  'Customer', 'Customer GSTIN', 'Place of supply', 'Supply type',
  'Taxable value', 'CGST', 'SGST', 'IGST', 'Total GST', 'Invoice total',
  'Payment method', 'Payment status',
] as const;

export function registerCsv(result: RegisterResult): string {
  const lines = [REGISTER_COLUMNS.join(',')];
  for (const row of result.rows) {
    lines.push([
      row.number,
      invoiceDay(row.issuedAt),
      row.financialYear,
      row.period,
      row.orderReference,
      row.customer,
      row.gstin ?? '',
      row.placeOfSupply,
      row.intraState ? 'Intra-state' : 'Inter-state',
      rupees(row.taxablePaise),
      rupees(row.cgstPaise),
      rupees(row.sgstPaise),
      rupees(row.igstPaise),
      rupees(row.taxPaise),
      rupees(row.totalPaise),
      row.paymentMethod,
      row.paymentStatus,
    ].map(csvCell).join(','));
  }
  const t = result.totals;
  lines.push(['Total', '', '', '', '', `${t.invoices} invoices`, '', '', '',
    rupees(t.taxablePaise), rupees(t.cgstPaise), rupees(t.sgstPaise), rupees(t.igstPaise),
    rupees(t.taxPaise), rupees(t.totalPaise), '', ''].map(csvCell).join(','));
  return lines.join('\r\n') + '\r\n';
}

export function invoiceDay(iso:string){
 return new Date(Date.parse(iso)+330*60000).toISOString().slice(0,10);
}

export async function allInvoices(read:(offset:number,size:number)=>Promise<{rows:any[];total:number}>){
 const result:any[]=[];
 const ids=new Set<string>();
 let total:number|undefined;
 do{
  const batch=await read(result.length,250);
  total??=batch.total;
  if(batch.total!==total||(!batch.rows.length&&result.length<total))throw Error('Invoice register changed. Retry.');
  for(const row of batch.rows){
   if(!row.order_id||ids.has(row.order_id))throw Error('Duplicate or missing invoice identity');
   ids.add(row.order_id);
   result.push(row);
  }
 }while(result.length<total);
 if(result.length!==total)throw Error('Incomplete invoice register');
 return result;
}
