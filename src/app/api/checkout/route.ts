import {prepaidAvailable,selectedPrepaidProvider} from '../../../lib/cashfree-lab-core';
import {cashfreeCheckout} from '../../../lib/cashfree-checkout';
import {providerOrderId} from '../../../lib/cashfree-checkout-core';
import {portalAllowed} from '../../../lib/auth-recovery';import {gstBreakdown} from '../../../lib/gst-core';import {gstSchema,checkGstRecipient} from '../../../lib/gst-checkout';
import {z} from 'zod';import {cartId,getCartSnapshot,detailsSchema,quote,sameOrigin} from '../../../lib/commerce';import {db,session} from '../../../lib/db';import {razor} from '../../../lib/razorpay';import {checked} from '../../../lib/operations';import {createHash} from 'node:crypto';
import {verifyCheckoutDelivery} from '../../../lib/checkout-shipping';
import {couponCode} from '../../../lib/coupon-core';
const coupon=z.string().max(32).optional().transform(v=>couponCode(v??''));
const method=z.enum(['cod','prepaid']);
export async function GET(){if(process.env.PT_PRIVATE_PREVIEW==='true'||process.env.VERCEL_ENV==='preview')return Response.json({checkoutEnabled:false,prepaidAvailable:false},{headers:{'Cache-Control':'no-store'}});try{const {data,error}=await db().from('commerce_settings').select('enabled,prepaid_enabled').eq('id',true).single();if(error)throw Error();return Response.json({checkoutEnabled:data.enabled===true,prepaidAvailable:data.enabled===true&&data.prepaid_enabled===true&&prepaidAvailable()},{headers:{'Cache-Control':'no-store'}});}catch{return Response.json({checkoutEnabled:false,prepaidAvailable:false},{status:503,headers:{'Cache-Control':'no-store'}});}}
export async function POST(req:Request){if(!sameOrigin(req))return new Response(null,{status:403});try{const body=z.object({pincode:z.string().regex(/^[1-9]\d{5}$/),state:z.string().trim().min(2).max(100),method,coupon,gst:gstSchema.optional()}).parse(await req.json());let gstPolicy:Awaited<ReturnType<typeof checkGstRecipient>>|undefined;if(body.gst){try{gstPolicy=await checkGstRecipient(body.gst,body)}catch{return Response.json({error:"GST billing and delivery state details are not approved or do not match. Verify GSTIN, address and pincode, or contact support."},{status:400})}}const cart=await getCartSnapshot(await cartId());const pricing=await quote(cart.items,body.pincode,body.method,body.state,body.coupon);const delivery=await verifyCheckoutDelivery(cart.items,body.pincode,body.method,pricing.total);return Response.json({...pricing,...(gstPolicy?{gstBreakdown:gstBreakdown(pricing.lines.map(l=>l.tax),pricing.shipping,pricing.cod,gstPolicy)}:{}),revision:cart.revision,liveServiceability:!!delivery});}catch{return Response.json({error:'Checkout unavailable for this cart, pincode or payment method.'},{status:400})}}
export async function PUT(req:Request){if(process.env.PT_PRIVATE_PREVIEW==='true'||process.env.VERCEL_ENV==='preview')return Response.json({error:'Order submission is disabled on the private preview.'},{status:403});if(!sameOrigin(req))return new Response(null,{status:403});let oid:string|undefined;try{
 const body=z.object({details:detailsSchema,method,coupon,gst:gstSchema.optional(),requestId:z.string().uuid(),revision:z.string().uuid(),total:z.number().int().positive().safe()}).parse(await req.json());const id=await cartId(),d=db();
 // Sandbox isolation runs HERE, before place_order_v3, so a sandbox run never creates an order
 // and never allocates FIFO stock. prepaidAvailable() requires the production environment;
 // migration 061 enforces the same rule in the database.
 if(body.method==='prepaid'&&!prepaidAvailable())return Response.json({error:'Online payment is not currently available. No order has been created.'},{status:409});
 let customerId:string|null=null;const {data:{user},error:authError}=await (await session()).auth.getUser();if(authError&&authError.name!=='AuthSessionMissingError')throw Error('Account unavailable');if(user?.email_confirmed_at&&await portalAllowed(user.id,'account')){if(user.email?.toLowerCase()!==body.details.email.toLowerCase())return Response.json({error:'Use your verified account email for checkout.'},{status:400});customerId=user.id;}
 const hash=createHash('sha256').update(JSON.stringify({details:body.details,method:body.method,total:body.total,...(body.coupon?{coupon:body.coupon}:{}),...(body.gst?{gst:body.gst}:{})})).digest('hex');
 // Do not repeat a provider check for a saved checkout intent; the SQL function verifies exact replay.
 if(process.env.CHECKOUT_REQUIRE_LIVE_SERVICEABILITY==='true'){const prior=await checked(d.from('orders').select('id').eq('checkout_cart_id',id).eq('checkout_cart_revision',body.revision).maybeSingle());if(!prior){const cart=await getCartSnapshot(id);if(cart.revision!==body.revision)throw Error('Cart changed');const price=await quote(cart.items,body.details.pincode,body.method,body.details.state,body.coupon);if(price.total!==body.total)throw Error('Price changed');await verifyCheckoutDelivery(cart.items,body.details.pincode,body.method,price.total);}}
 const placed=await checked(d.rpc('place_order_v3',{rid:body.requestId,cid:id,rev:body.revision,ihash:hash,details:{...body.details,coupon:body.coupon},method:body.method,expected_total:body.total,customer_id:customerId,recipient:body.gst??null}));oid=placed.id;if(typeof oid!=='string')throw Error('Order reference unavailable');
 const order=await checked(d.from('orders').select('id,status,payment_status,payment_method,total_paise,gateway_order_id').eq('id',oid).eq('checkout_cart_id',id).single());if(!order)throw Error('Saved order unavailable');if(order.status==='cancelled')return Response.json({error:'This order was cancelled; contact support.',reference:oid},{status:409});
 if(order.status==='confirmed'&&(order.payment_method==='cod'||order.payment_status==='paid'))return Response.json({id:oid,confirmed:true});
 const provider=selectedPrepaidProvider();
 const origin=(process.env.APP_ORIGIN??'').trim();
 /* A customer returning to an unpaid order resumes the provider order already created for it.
    Cashfree rejects a duplicate order_id, so the live session is read back instead. */
 if(order.gateway_order_id){
  if(provider==='cashfree'){
   const resumed=await cashfreeCheckout().session(oid,Number(order.total_paise)).catch(()=>null);
   if(!resumed)return Response.json({id:oid,confirmed:false,gateway:order.gateway_order_id,provider:'cashfree',expired:true,amount:order.total_paise});
   return Response.json({id:oid,confirmed:false,gateway:order.gateway_order_id,provider:'cashfree',paymentSessionId:resumed.paymentSessionId,mode:cashfreeCheckout().mode,amount:order.total_paise});
  }
  return Response.json({id:oid,confirmed:false,gateway:order.gateway_order_id,provider:'razorpay',key:process.env.RAZORPAY_KEY_ID,amount:order.total_paise});
 }
 if(!await checked(d.rpc('claim_operation',{oid,k:'gateway_setup'})))return Response.json({id:oid,confirmed:false,pendingSetup:true});
 try{
  let gatewayId:string,payload:Record<string,unknown>;
  let environment:'sandbox'|'production'='production';
  if(provider==='cashfree'){
   const client=cashfreeCheckout();
   const created=await client.createOrder({orderId:oid,paise:Number(order.total_paise),
    mobile:String(body.details.mobile??''),name:body.details.name,email:body.details.email,origin});
   if(created.providerOrderId!==providerOrderId(oid))throw Error('Gateway mismatch');
   gatewayId=created.providerOrderId;
   // customerCheckoutMode() already refused anything but production above; assert it rather than assume.
   if(client.mode!=='production')throw Error('Customer checkout resolved a non-production Cashfree environment');
   environment='production';
   payload={provider:'cashfree',paymentSessionId:created.paymentSessionId,mode:client.mode};
  }else{
   const gateway=await razor('orders',{amount:order.total_paise,currency:'INR',receipt:oid});
   if(typeof gateway.id!=='string'||gateway.amount!==order.total_paise||gateway.currency!=='INR')throw Error('Gateway mismatch');
   gatewayId=gateway.id;
   payload={provider:'razorpay',key:process.env.RAZORPAY_KEY_ID};
  }
  await checked(d.from('orders').update({gateway_order_id:gatewayId,payment_provider:provider,payment_environment:environment}).eq('id',oid).is('gateway_order_id',null));
  await checked(d.from('jobs').update({status:'done',updated_at:new Date().toISOString(),error:null}).eq('order_id',oid).eq('kind','gateway_setup'));
  return Response.json({id:oid,confirmed:false,gateway:gatewayId,amount:order.total_paise,...payload});}
 catch{await d.from('jobs').update({status:'review',error:'Gateway creation uncertain. Inspect provider receipt before retry.',updated_at:new Date().toISOString()}).eq('order_id',oid).eq('kind','gateway_setup');throw Error('Payment setup uncertain');}
 }catch{return Response.json({error:oid?'Order saved but payment setup needs review. Contact support with the reference; do not submit again.':'Order could not be placed. Recheck price and availability; if the request was interrupted, keep the same checkout attempt.',reference:oid},{status:400})}}
