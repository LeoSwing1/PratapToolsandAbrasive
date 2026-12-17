import {mailConfigured,sendTransactional} from './mail-provider';
import 'server-only';
import {db} from './db';
import {checked} from './operations';
import {invoicePdf} from './invoice-pdf';
export async function sendOwnerAlert(){
 const to=process.env.OWNER_NOTIFICATION_EMAIL?.trim(), from=process.env.NOTIFICATION_FROM?.trim();
 if(process.env.OWNER_NOTIFICATIONS_ENABLED!=='true'||!to||!from||!mailConfigured()||!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(to))return {status:'disabled'};
 const d=db();const rows=await checked(d.rpc('claim_owner_alert',{to_email:to,from_email:from}));const a=rows?.[0];if(!a)return {status:'idle'};
 const titles:Record<string,string>={confirmed:'New confirmed order',invoice:'Invoice issued',awb:'AWB assigned',label:'Shipping label ready',shipped:'Order shipped',out_for_delivery:'Order out for delivery',delivered:'Order delivered',rto_initiated:'Return to sender initiated',rto_delivered:'Shipment returned to sender',delivery_exception:'Delivery exception'};
 const title=titles[a.kind];const p=a.payload;const detail=a.kind==='confirmed'?`Total INR ${(Number(p.total_paise)/100).toFixed(2)}\nPayment: ${p.payment_method} / ${p.payment_status}`:a.kind==='invoice'?`Invoice: ${p.number}`:a.kind==='awb'?`AWB: ${p.awb}\nCourier: ${p.courier??'Not recorded'}`:a.kind==='label'?'Shipping label available in dispatch centre.':`AWB: ${p.awb}\nCourier: ${p.courier??'Not recorded'}\nCourier status: ${p.status}\n${p.description??''}`;
 const finish=(patch:object)=>checked(d.from('owner_alerts').update({...patch,updated_at:new Date().toISOString()}).eq('id',a.id).eq('status','running'));
 try{
  if(a.recipient!==to||a.sender!==from){await finish({status:'review',error:'Recipient or sender changed after initial claim'});return {status:'review'};}
  const attachments=a.kind==='invoice'&&process.env.OWNER_INVOICE_ATTACHMENTS==='true'?[{filename:'invoice.pdf',content:(await invoicePdf(await checked(d.from('invoices').select('*').eq('order_id',a.order_id).single()))).toString('base64')}]:undefined;
  const response=await sendTransactional({from:a.sender,to:[a.recipient],subject:'NEW PRATAP TOOL & ABRASIVE — '+title,text:`${title}\nOrder: ${a.order_id}\n${detail}\nOpen the authenticated admin workspace for details.`,attachments},'pt-owner-'+a.id);
  if(response.status===429&&a.attempts<3){await finish({status:'retry',next_attempt_at:new Date(Date.now()+300000*a.attempts).toISOString(),error:'Provider rate limit'});return {status:'retry'};}
  if(!response.ok)throw Error('Provider rejected request');const result=await response.json();if(typeof result.id!=='string')throw Error('Acceptance not confirmed');
  await finish({status:'accepted',provider_id:result.id,error:null});return {status:'accepted'};
 }catch{await finish({status:'review',error:'Send failed or uncertain; verify provider before replay'});return {status:'review'};}
}
