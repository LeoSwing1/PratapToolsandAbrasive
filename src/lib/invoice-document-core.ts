/* A structured view of an issued invoice, for the branded A4 PDF.

   The invoice snapshot is immutable: it carries the seller, customer, items, fees and tax rates
   exactly as they stood when the invoice was issued. Nothing here recomputes tax — it only
   arranges what the snapshot already holds, using the same place-of-supply rule as
   invoice-lines.ts so the branded PDF can never disagree with the text invoice. A test pins
   the two against each other.

   Pure: no pdf-lib, no database, no environment. */

export type InvoiceParty = {
  name: string; address: string; gstin: string | null; stateCode: string | null;
  phone?: string | null; email?: string | null;
};
export type InvoiceRow = {
  description: string; warranty?:string; sku: string; hsn: string; quantity: number;
  unitPaise: number; grossPaise: number; discountPaise: number; taxablePaise: number;
  gstPercent: number; cgstPaise: number; sgstPaise: number; igstPaise: number; amountPaise: number;
};
export type InvoiceDocument = {
  title: string; number: string; issuedAt: string; financialYear: string;
  orderId: string; orderReference: string; placeOfSupply: string; intraState: boolean;
  seller: InvoiceParty; billTo: InvoiceParty; shipTo: InvoiceParty; separateBilling: boolean;
  rows: InvoiceRow[];
  totals: {
    taxablePaise: number; cgstPaise: number; sgstPaise: number; igstPaise: number;
    taxPaise: number; discountPaise: number; grandTotalPaise: number;
  };
  amountInWords: string;
  payment: {method: string; status: string; reference: string | null; couponCode: string | null};
  thankYou: string;
};

export const INVOICE_THANK_YOU =
  'Thank you for shopping with NEW PRATAP TOOL & ABRASIVE. We appreciate your business and look forward to serving you again.';

export const rupees = (paise: number) => (Number(paise) / 100).toFixed(2);

/* Indian numbering: crore, lakh, thousand. Used for the statutory amount in words. */
const ONES = ['', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten',
  'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen'];
const TENS = ['', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty', 'Ninety'];

function underThousand(n: number): string {
  if (n < 20) return ONES[n];
  if (n < 100) return (TENS[Math.floor(n / 10)] + (n % 10 ? ' ' + ONES[n % 10] : ''));
  return ONES[Math.floor(n / 100)] + ' Hundred' + (n % 100 ? ' ' + underThousand(n % 100) : '');
}

export function numberToWords(value: number): string {
  if (!Number.isFinite(value) || value < 0) throw new Error('A whole non-negative amount is required');
  const n = Math.floor(value);
  if (n === 0) return 'Zero';
  const parts: string[] = [];
  const crore = Math.floor(n / 10000000);
  const lakh = Math.floor((n % 10000000) / 100000);
  const thousand = Math.floor((n % 100000) / 1000);
  const rest = n % 1000;
  if (crore) parts.push(underThousand(crore) + ' Crore');
  if (lakh) parts.push(underThousand(lakh) + ' Lakh');
  if (thousand) parts.push(underThousand(thousand) + ' Thousand');
  if (rest) parts.push(underThousand(rest));
  return parts.join(' ');
}

export function amountInWords(paise: number): string {
  if (!Number.isInteger(paise) || paise < 0) throw new Error('Amount must be whole paise, not negative');
  const whole = Math.floor(paise / 100);
  const fraction = paise % 100;
  const rupeeWords = `Rupees ${numberToWords(whole)}`;
  return fraction
    ? `${rupeeWords} and ${numberToWords(fraction)} Paise Only`
    : `${rupeeWords} Only`;
}

/* Indian financial year, which runs April to March. */
export function financialYear(iso: string): string {
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) throw new Error('Invalid issue date');
  // Interpret in IST, since the invoice is issued under Indian GST rules.
  const ist = new Date(date.getTime() + 5.5 * 3600 * 1000);
  const year = ist.getUTCFullYear();
  const start = ist.getUTCMonth() >= 3 ? year : year - 1;
  return `${start}-${String((start + 1) % 100).padStart(2, '0')}`;
}

/* Same rule as invoice-lines.ts: an intra-state supply splits into CGST and SGST, otherwise IGST.
   The halves use floor and ceil so they always re-add to the snapshot's exact tax. */
function split(taxPaise: number, intraState: boolean) {
  const tax = Number(taxPaise);
  return intraState
    ? {cgstPaise: Math.floor(tax / 2), sgstPaise: Math.ceil(tax / 2), igstPaise: 0}
    : {cgstPaise: 0, sgstPaise: 0, igstPaise: tax};
}

export function invoiceDocument(
  invoice: any,
  contact: {phone?: string | null; email?: string | null} = {},
): InvoiceDocument {
  const snapshot = invoice?.snapshot;
  if (!snapshot?.seller || !snapshot?.order || !Array.isArray(snapshot?.items))
    throw new Error('Invoice snapshot is incomplete');

  const {seller, order, destination_code: destinationCode} = snapshot;
  const fees = snapshot.fees ?? [];
  const intraState = seller.state_code === destinationCode;
  const recipient = order.gst_recipient ?? null;

  const rows: InvoiceRow[] = snapshot.items.map((item: any) => {
    const quantity = Number(item.quantity);
    const unitPaise = Number(item.unit_paise);
    const originalUnit = Number(item.original_unit_paise ?? item.unit_paise);
    const taxPaise = Number(item.tax_paise);
    const grossPaise = unitPaise * quantity;
    return {
      description: String(item.name),
      warranty: warrantyText(item.warranty_terms,quantity),
      sku: String(item.sku),
      hsn: String(item.hsn),
      quantity,
      unitPaise,
      grossPaise,
      discountPaise: originalUnit > unitPaise ? (originalUnit - unitPaise) * quantity : 0,
      taxablePaise: grossPaise - taxPaise,
      gstPercent: Number(item.gst_bps_snapshot) / 100,
      ...split(taxPaise, intraState),
      amountPaise: grossPaise,
    };
  });

  for (const fee of fees) {
    const taxPaise = Number(fee.tax_paise);
    const grossPaise = Number(fee.gross_paise);
    rows.push({
      description: fee.kind === 'shipping' ? 'Delivery charges' : 'COD handling charges',
      sku: '—',
      hsn: String(fee.sac),
      quantity: 1,
      unitPaise: grossPaise,
      grossPaise,
      discountPaise: 0,
      taxablePaise: grossPaise - taxPaise,
      gstPercent: Number(fee.gst_bps) / 100,
      ...split(taxPaise, intraState),
      amountPaise: grossPaise,
    });
  }

  const feeTax = fees.reduce((sum: number, f: any) => sum + Number(f.tax_paise), 0);
  const taxPaise = Number(order.tax_paise) + feeTax;
  const grandTotalPaise = Number(order.total_paise);

  /* The summary must be the sum of the printed lines, not a second split of the aggregate.
     Splitting the total separately could leave the CGST column adding to one figure while the
     CGST total showed another, by a paise, whenever an odd line tax was rounded. */
  const totalsSplit = rows.reduce(
    (sum, row) => ({
      cgstPaise: sum.cgstPaise + row.cgstPaise,
      sgstPaise: sum.sgstPaise + row.sgstPaise,
      igstPaise: sum.igstPaise + row.igstPaise,
    }),
    {cgstPaise: 0, sgstPaise: 0, igstPaise: 0},
  );

  const shipTo: InvoiceParty = {
    name: String(order.customer_name),
    address: `${order.address}, ${order.city}, ${order.state} ${order.pincode}`,
    gstin: null, stateCode: destinationCode ?? null,
    phone: order.mobile ?? null, email: order.email ?? null,
  };
  const billTo: InvoiceParty = recipient
    ? {
      name: String(recipient.business_name),
      address: `${recipient.address}, ${recipient.city}, ${recipient.state} ${recipient.pincode}`,
      gstin: String(recipient.gstin), stateCode: String(recipient.gstin).slice(0, 2),
      phone: order.mobile ?? null, email: order.email ?? null,
    }
    : shipTo;

  return {
    title: 'TAX INVOICE',
    number: String(invoice.number),
    issuedAt: new Date(invoice.issued_at).toLocaleString('en-IN', {timeZone: 'Asia/Kolkata'}) + ' IST',
    financialYear: financialYear(invoice.issued_at),
    orderId: String(order.id),
    orderReference: String(order.id).slice(0, 8).toUpperCase(),
    placeOfSupply: `${recipient?.state ?? order.state ?? ''} (${destinationCode})`.trim(),
    intraState,
    seller: {
      name: String(seller.seller_name),
      address: String(seller.seller_address),
      gstin: String(seller.gstin),
      stateCode: String(seller.state_code),
      /* Prefer what the invoice itself recorded. Current settings are only a fallback for
         invoices issued before the contact was snapshotted, so a reprint of an old invoice never
         silently shows a number the business no longer uses as if it had been printed then. */
      phone: seller.support_phone ?? contact.phone ?? null,
      email: seller.support_email ?? contact.email ?? null,
    },
    billTo, shipTo,
    separateBilling: !!recipient,
    rows,
    totals: {
      taxablePaise: grandTotalPaise - taxPaise,
      ...totalsSplit,
      taxPaise,
      discountPaise: Number(order.discount_paise ?? 0),
      grandTotalPaise,
    },
    amountInWords: amountInWords(grandTotalPaise),
    payment: {
      method: String(order.payment_method),
      status: String(order.payment_status),
      reference: order.gateway_payment_id ?? order.gateway_order_id ?? null,
      couponCode: Number(order.discount_paise ?? 0) > 0 ? (order.coupon_code ?? null) : null,
    },
    thankYou: INVOICE_THANK_YOU,
  };
}

export function warrantyText(terms:unknown,quantity:number){
 if(!Array.isArray(terms)||!terms.length)return undefined;
 let units=0;
 const parts=[];
 for(const term of terms){
  if(!Number.isInteger(term?.quantity)||term.quantity<1||!Number.isInteger(term.months)||term.months<0||term.months>600)return undefined;
  units+=term.quantity;
  parts.push((terms.length===1?'':term.quantity+' x ')+(term.months===0?'no warranty':term.months+' month'+(term.months===1?'':'s')));
 }
 return units===quantity?'Warranty: '+parts.join(', '):undefined;
}
