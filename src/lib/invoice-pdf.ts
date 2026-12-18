import 'server-only';
import {brandedInvoicePdf} from './invoice-pdf-branded';
import {content} from './storefront';
import {renderCommercePdf} from './document-render';
export async function documentPdf(lines:string[]){return renderCommercePdf(lines);}
export async function invoicePdf(invoice:unknown){const c=await content();return brandedInvoicePdf(invoice,{phone:c.support_phone,email:c.support_email});}
