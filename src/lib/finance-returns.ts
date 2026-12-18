import 'server-only';
import {db,admin,session} from './db';import {checked} from './operations';import {cashfreeCheckout} from './cashfree-checkout';import {cashfreeCustomerCheckoutAvailable,providerOrderId} from './cashfree-checkout-core';import {planRefund,refundEvidence,readCashfreePayment} from './cashfree-reconciliation-core';
export async function adminActor(){if(!await admin())throw Error('Forbidden');const {data:{user}}=await (await session()).auth.getUser();if(!user)throw Error('Forbidden');return user.id;}
async function commercialPayment(orderId:string,paymentId?:string){
 if(!cashfreeCustomerCheckoutAvailable(process.env))throw Error('Commercial payments unavailable');
 const o=await checked(db().from('orders').select('id,payment_environment,payment_provider,payment_method,payment_status,total_paise,gateway_order_id,gateway_payment_id').eq('id',orderId).single());
 if(!o||o.payment_provider!=='cashfree'||o.payment_environment!=='production'||o.payment_method!=='prepaid'||
    o.payment_status!=='paid'||o.gateway_order_id!==providerOrderId(orderId)||!o.gateway_payment_id||
    (paymentId!==undefined&&paymentId!==o.gateway_payment_id))throw Error('No matched Cashfree capture');
 return o;
}
export async function syncPayment(orderId:string){
 const d=db();
 const o=await commercialPayment(orderId);
 const now=new Date().toISOString();
 /* Two reads: Cashfree carries no refunded total on the payment, so it is summed from the order's
    own refund list. A missing list is treated as unknown, never as zero. */
 const provider=cashfreeCheckout();
 const [payments,refunds]=await Promise.all([provider.payments(orderId),provider.refunds(orderId)]);
 const row=readCashfreePayment(payments,refunds,o);
 await checked(d.from('payment_reconciliation').upsert({order_id:orderId,...row,synced_at:now}));
 await checked(d.from('orders').update({finance_checked_at:now}).eq('id',orderId));
 return row;
}

export async function syncNextPayment(){if(process.env.FINANCE_SYNC_ENABLED!=='true'||!cashfreeCustomerCheckoutAvailable(process.env))return {status:'disabled'};const rows=await checked(db().from('orders').select('id').eq('payment_method','prepaid').eq('payment_status','paid').eq('payment_environment','production').eq('payment_provider','cashfree').not('gateway_payment_id','is',null).lt('finance_checked_at',new Date(Date.now()-3600000).toISOString()).order('finance_checked_at').limit(1));if(rows?.[0]){await syncPayment(rows[0].id);return {status:'done'};}return {status:'idle'};}
export async function processRefund(){
 if(process.env.REFUNDS_ENABLED!=='true'||!cashfreeCustomerCheckoutAvailable(process.env))return {status:'disabled'};
 const d=db();
 const rows=await checked(d.rpc('claim_refund'));
 const j=rows?.[0];
 if(!j)return {status:'idle'};
 try{
  const provider=cashfreeCheckout();
  const order=await commercialPayment(j.order_id,j.payment_id);
  let response;
  if(j.provider_id){
   /* Already raised. Read it back rather than raising a second refund. */
   response=await provider.refundStatus(j.order_id,j.id);
  }else{
   /* Verify the capture against the provider before moving money. `evidence` throws unless the
      order is PAID with exactly one successful payment for the exact amount. */
   const {result,payments}=await provider.evidence(j.order_id,Number(order.total_paise));
   if(result.status!=='verified-sandbox'||result.paymentId!==order.gateway_payment_id)throw Error('Capture not verified');
   const prior=planRefund(payments,await provider.refunds(j.order_id),order,j);
   response=prior??await provider.refund({orderId:j.order_id,paise:Number(j.amount_paise),reference:j.id});
  }
  const r=refundEvidence(response,j,order);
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
 const order=await commercialPayment(j.order_id,j.payment_id);
 const r=refundEvidence(await cashfreeCheckout().refundStatus(j.order_id,j.id),j,order);
 await checked(d.rpc('recover_refund',{rid:j.id,pid:r.id,st:r.status,who}));
}
