import 'server-only';
import {db} from './db';
import {allInvoices} from './gst-register-core';

export async function invoiceRegister(){
 const d=db();
 return allInvoices(async (offset,size)=>{
  // Stable ascending order keeps new invoices at the end during long exports.
  const r=await d.from('invoices').select('number,issued_at,order_id,snapshot',{count:'exact'})
   .order('issued_at').order('order_id').range(offset,offset+size-1);
  if(r.error||!r.data||r.count===null)throw Error('Invoice register unavailable');
  return {rows:r.data,total:r.count};
 });
}
