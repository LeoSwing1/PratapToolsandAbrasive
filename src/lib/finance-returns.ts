import 'server-only';
import {db,admin,session} from './db';import {checked} from './operations';import {cashfreeCheckout} from './cashfree-checkout';import {cashfreeCustomerCheckoutAvailable} from './cashfree-checkout-core';import {cashfreeRefundRequest,readCashfreeRefund,readCashfreePayment} from './cashfree-reconciliation-core';
export async function adminActor(){if(!await admin())throw Error('Forbidden');const {data:{user}}=await (await session()).auth.getUser();if(!user)throw Error('Forbidden');return user.id;}
export async function syncPayment(orderId:string){
 const d=db();
 const o=await checked(d.from('orders').select('id,gateway_order_id,gateway_payment_id,total_paise,payment_status,payment_method').eq('id',orderId).single());
 if(!o||o.payment_method!=='prepaid'||o.payment_status!=='paid'||!o.gateway_payment_id||!o.gateway_order_id)throw Error('No captured payment');
 const now=new Date().toISOString();
 await checked(d.from('orders').update({finance_checked_at:now}).eq('id',orderId));
 /* Two reads: Cashfree carries no refunded total on the payment, so it is summed from the order's
    own refund list. A missing list is treated as unknown, never as zero. */
 const provider=cashfreeCheckout();
 const [payments,refunds]=await Promise.all([provider.payments(orderId),provider.refunds(orderId)]);
 const row=readCashfreePayment(payments,refunds,o);
 await checked(d.from('payment_reconciliation').upsert({order_id:orderId,...row,synced_at:now}));
 return row;
}

export async function syncNextPayment(){if(process.env.FINANCE_SYNC_ENABLED!=='true'||!cashfreeCustomerCheckoutAvailable(process.env))return {status:'disabled'};const rows=await checked(db().from('orders').select('id').eq('payment_method','prepaid').eq('payment_status','paid').not('gateway_payment_id','is',null).lt('finance_checked_at',new Date(Date.now()-3600000).toISOString()).order('finance_checked_at').limit(1));if(rows?.[0]){await syncPayment(rows[0].id);return {status:'done'};}return {status:'idle'};}
export async function processRefund(){
 if(process.env.REFUNDS_ENABLED!=='true'||!cashfreeCustomerCheckoutAvailable(process.env))return {status:'disabled'};
 const d=db();
 const rows=await checked(d.rpc('claim_refund'));
 const j=rows?.[0];
 if(!j)return {status:'idle'};
 const provider=cashfreeCheckout();
 try{
  let response;
  if(j.provider_id){
   /* Already raised. Read it back rather than raising a second refund. */
   response=await provider.refundStatus(j.order_id,j.id);
  }else{
   /* Verify the capture against the provider before moving money. `evidence` throws unless the
      order is PAID with exactly one successful payment for the exact amount. */
   const {result}=await provider.evidence(j.order_id,Number(j.amount_paise));
   if(result.status!=='verified-sandbox')throw Error('Capture not verified');
   const already=await provider.refunds(j.order_id);
   const prior=Array.isArray(already)?already.filter((x:{refund_id?:unknown})=>x?.refund_id===j.id):[];
   /* The refund id is the job uuid, so an uncertain earlier attempt is resumed, not repeated. */
   response=prior.length?prior[0]:await provider.refund({orderId:j.order_id,paise:Number(j.amount_paise),reference:j.id});
  }
  const r=readCashfreeRefund(response,j);
  await checked(d.rpc('finish_refund',{rid:j.id,pid:r.id,st:r.status,err:r.status==='failed'?'Provider reported failure':null}));
  return {status:r.status};
 }catch{
  await checked(d.rpc('finish_refund',{rid:j.id,pid:null,st:'review',err:'Provider outcome uncertain; inspect refund before any further action'}));
  throw Error('Refund requires review');
 }
}

export async function recoverRefund(jobId:string){
 const who=await adminActor();
 const d=db();
 const j=await checked(d.from('refund_jobs').select('*').eq('id',jobId).eq('status','review').single());
 if(!j)throw Error('Invalid refund recovery');
 /* Cashfree is read back by the refund id we supplied, so the owner confirms the job, not a
    provider reference copied by hand. Nothing is recorded unless the provider returns that refund. */
 const r=readCashfreeRefund(await cashfreeCheckout().refundStatus(j.order_id,j.id),j);
 await checked(d.rpc('recover_refund',{rid:j.id,pid:r.id,st:r.status,who}));
}
