import 'server-only';
import {invoiceLines} from './invoice-lines';
import {renderCommercePdf} from './document-render';
export async function documentPdf(lines:string[]){return renderCommercePdf(lines);}
export async function invoicePdf(invoice:unknown){return documentPdf(invoiceLines(invoice));}
