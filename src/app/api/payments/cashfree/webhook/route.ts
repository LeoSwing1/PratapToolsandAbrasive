import {db} from '../../../../../lib/db';
import {verifyCashfreeSignature} from '../../../../../lib/cashfree-verification';
import {cashfreeCredentials,readWebhook} from '../../../../../lib/cashfree-checkout-core';
import {cashfreeCheckout} from '../../../../../lib/cashfree-checkout';

/* Cashfree payment webhook.

   The signature is checked over the exact raw bytes before anything is parsed, so an unsigned or
   tampered body never reaches the order ledger. A valid signature still is not enough to mark an
   order paid: the amount and payment identity are re-read from Cashfree and validated, and the
   capture goes through the same capture_order RPC the rest of the platform uses, keyed on the
   provider event id so a replayed delivery cannot capture twice. */
export async function POST(req:Request){
 const raw=Buffer.from(await req.arrayBuffer());
 const credentials=cashfreeCredentials();
 if(!credentials)return new Response(null,{status:404});
 const timestamp=req.headers.get('x-webhook-timestamp')??'';
 const signature=req.headers.get('x-webhook-signature')??'';
 if(!verifyCashfreeSignature(raw,timestamp,signature,credentials.secret))return new Response(null,{status:401});

 let body:unknown;
 try{body=JSON.parse(raw.toString('utf8'))}catch{return new Response(null,{status:400})}

 const outcome=readWebhook(body,req.headers.get('x-webhook-attempt-id'));
 if(outcome.kind==='ignored')return Response.json({received:true,ignored:outcome.reason});

 try{
  const order=await db().from('orders').select('id,total_paise,gateway_order_id,payment_method')
   .eq('id',outcome.orderId).maybeSingle();
  if(order.error)throw Error('Order lookup failed');
  if(!order.data)return Response.json({received:true,ignored:'unknown order'});
  if(order.data.gateway_order_id&&order.data.gateway_order_id!==outcome.providerOrderId)
   return Response.json({received:true,ignored:'gateway reference mismatch'});

  // Re-read from the provider: the webhook body is a notification, not proof.
  const {result}=await cashfreeCheckout().evidence(outcome.orderId,Number(order.data.total_paise));
  if(result.status!=='verified-sandbox')return Response.json({received:true,ignored:'evidence not verified'});
  if(result.paymentId!==outcome.paymentId)return Response.json({received:true,ignored:'payment identity mismatch'});

  const captured=await db().rpc('capture_order',{
   gid:outcome.providerOrderId,pid:result.paymentId,
   amount:Number(order.data.total_paise),eid:'cashfree:'+outcome.eventId});
  if(captured.error)throw captured.error;
  return Response.json({received:true});
 }catch{
  // 500 asks Cashfree to retry; capture_order is idempotent on eid, so a retry is safe.
  return new Response(null,{status:500});
 }
}
