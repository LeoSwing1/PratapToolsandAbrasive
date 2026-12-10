import assert from 'node:assert/strict';
import {PDFDocument} from 'pdf-lib';
import {renderCommercePdf,renderAlternateInvoicePdf} from '../src/lib/document-render.ts';
import {invoiceLines} from '../src/lib/invoice-lines.ts';
import {creditNoteLines} from '../src/lib/credit-note-core.ts';
// In-memory verification fixtures only; no database writes, no document delivery or print jobs.
const seller={seller_name:'Verification seller',seller_address:'Verification address',gstin:'TEST ONLY',state_code:'09'};
const order={id:'verification-order',customer_name:'Verification recipient',address:'Test address',city:'Test city',state:'Test state',pincode:'123456',total_paise:11800,tax_paise:1800,payment_method:'prepaid',payment_status:'paid'};
const line={name:'Verification item',sku:'TEST ONLY',hsn:'8201',quantity:2,unit_paise:5900,gst_bps_snapshot:1800,tax_paise:1800};
const stamp='2026-12-01T05:00:00Z';
const invoice={number:'TEST-INVOICE',issued_at:stamp,snapshot:{seller,order,items:[line],destination_code:'09',fees:[]}};
const credit={number:'TEST-CREDIT',status:'issued',issued_at:stamp,order_id:order.id,snapshot:{seller,order,line:{...line,quantity:1},destination_code:'09',invoice_number:invoice.number,invoice_issued_at:stamp,gross_paise:5900,tax_paise:900,cgst_paise:450,sgst_paise:450,igst_paise:0,original_quantity:2,refund_reference:'verification-refund',reason:'Returned goods'}};
const businessInvoice={...invoice,snapshot:{...invoice.snapshot,order:{...order,gst_recipient:{gstin:'TEST ONLY',business_name:'Verification business',address:'Registered test address',city:'Test city',state:'Test state',pincode:'123457'}}}};
assert.ok(invoiceLines(businessInvoice).some(line=>line.startsWith('Recipient GSTIN:')));
for(const lines of [invoiceLines(invoice),invoiceLines(businessInvoice),creditNoteLines(credit)]){const bytes=await renderCommercePdf(lines);assert.equal(bytes.subarray(0,5).toString(),'%PDF-');const pdf=await PDFDocument.load(bytes);assert.ok(pdf.getPageCount()>=1);const {width,height}=pdf.getPage(0).getSize();assert.ok(Math.abs(width-595.28)<.1&&Math.abs(height-841.89)<.1);}
const multi=await PDFDocument.load(await renderCommercePdf(Array(100).fill('Long test line '.repeat(50))));assert.ok(multi.getPageCount()>1);
await assert.rejects(renderCommercePdf(['प्रयोग']),/unsupported/);
console.log('PASS PDF generation, parsing, A4 dimensions, pagination, unsupported character handling. No external actions.');

for(const [format,w,h] of [["A5",148,210],["58mm",58,200],["80mm",80,200]]){const p=await PDFDocument.load(await renderAlternateInvoicePdf(invoiceLines(businessInvoice),format));assert.ok(p.getPageCount()>=1);for(const page of p.getPages()){const size=page.getSize();assert.ok(Math.abs(size.width-w*72/25.4)<.1&&Math.abs(size.height-h*72/25.4)<.1);}}
console.log("PASS alternate invoice page formats (manual downloads only)");
