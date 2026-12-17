import {redirect} from 'next/navigation';
import {db} from '../../../../../lib/db';
import {cashfreeCheckoutAvailable,paymentView} from '../../../../../lib/cashfree-checkout-core';
import {cashfreeCheckout} from '../../../../../lib/cashfree-checkout';
import {accessibleOrder} from '../../../../../lib/order-access';

/* Cashfree return URL.

   The customer lands here after the hosted payment page. Arriving here proves nothing, so the
   outcome is read from the provider and, when it is genuinely paid, captured through the same
   RPC the webhook uses. The customer is then sent to the order's payment screen, which renders
   stored state rather than anything carried in this URL. */
export async function GET(req:Request){
 const url=new URL(req.url);
 const orderId=url.searchParams.get('order')??'';
 if(!/^[0-9a-f-]{36}$/i.test(orderId))redirect('/cart');
 if(!cashfreeCheckoutAvailable())redirect('/order/'+orderId+'/payment?state=unavailable');

 // Only someone who holds this order may trigger a provider read for it.
 const owned=await accessibleOrder(orderId).catch(()=>null);
 if(!owned)redirect('/track?notice='+encodeURIComponent('Sign in to your order using its number and mobile to see the payment result.'));

 let state:'paid'|'pending'|'failed'='pending';
 try{
  const client=cashfreeCheckout();
  const {result}=await client.evidence(orderId,Number(owned.total_paise)).catch(async()=>{
   const raw=await client.state(orderId);
   return {result:{status:paymentView(raw.orderStatus,raw.payments)==='paid'?'inconclusive':'not-paid'} as const};
  });
  if(result.status==='verified-sandbox'){
   const captured=await db().rpc('capture_order',{
    gid:'pt_'+orderId.toLowerCase().replaceAll('-',''),pid:result.paymentId,
    amount:Number(owned.total_paise),eid:'cashfree:return:'+result.paymentId});
   state=captured.error?'pending':'paid';
  }else{
   const raw=await client.state(orderId);
   state=paymentView(raw.orderStatus,raw.payments);
  }
 }catch{
  state='pending';
 }
 redirect('/order/'+orderId+'/payment?state='+state);
}
