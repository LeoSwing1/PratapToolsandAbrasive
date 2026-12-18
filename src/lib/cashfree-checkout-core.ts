/* Pure rules for the Cashfree customer checkout. No network, no database, no secrets read at
   import time, so every rule below is unit-tested directly against fixtures.

   Cashfree is the selected provider. Until merchant approval and PNB verification land, this path
   is restricted to the sandbox endpoint: `checkoutMode` returns 'disabled' in production unless
   production has been explicitly approved AND production credentials exist, which is deliberately
   two separate switches so neither can be flipped by accident. */

export type Env=Record<string,string|undefined>;
export type CheckoutMode='sandbox'|'production'|'disabled';

const SANDBOX_ROOT='https://sandbox.cashfree.com/pg';
const PRODUCTION_ROOT='https://api.cashfree.com/pg';
export const CASHFREE_API_VERSION='2025-01-01';

const placeholder=(v?:string)=>!v||!v.trim()||v.trim()==='0000000000';

/* Which Cashfree environment this deployment may talk to, if any. */
export function checkoutMode(env:Env=process.env):CheckoutMode{
 if(env.PT_PRIVATE_PREVIEW==='true'||env.VERCEL_ENV==='preview')return 'disabled';
 if(env.CASHFREE_CHECKOUT_ENABLED!=='true')return 'disabled';
 const live=!placeholder(env.CASHFREE_CLIENT_ID)&&!placeholder(env.CASHFREE_CLIENT_SECRET);
 if(live&&env.CASHFREE_PRODUCTION_APPROVED==='true')return 'production';
 // A production deployment never silently falls back to sandbox money.
 if(env.NODE_ENV==='production'||env.VERCEL_ENV==='production')return 'disabled';
 const sandbox=!placeholder(env.CASHFREE_SANDBOX_CLIENT_ID)&&!placeholder(env.CASHFREE_SANDBOX_CLIENT_SECRET);
 return sandbox?'sandbox':'disabled';
}

export function cashfreeCredentials(env:Env=process.env){
 const mode=checkoutMode(env);
 if(mode==='disabled')return null;
 return mode==='production'
  ?{mode,root:PRODUCTION_ROOT,id:env.CASHFREE_CLIENT_ID!.trim(),secret:env.CASHFREE_CLIENT_SECRET!.trim()}
  :{mode,root:SANDBOX_ROOT,id:env.CASHFREE_SANDBOX_CLIENT_ID!.trim(),secret:env.CASHFREE_SANDBOX_CLIENT_SECRET!.trim()};
}

export const cashfreeCheckoutAvailable=(env:Env=process.env)=>checkoutMode(env)!=='disabled';

/* Which environment may serve a REAL CUSTOMER.

   Master 34 audit finding: checkoutMode() resolving to 'sandbox' was enough for prepaid checkout
   to be offered to the public. A customer then reached /api/checkout, which created the order and
   allocated FIFO stock before anything knew the payment was a sandbox run.

   A sandbox run is an owner test. It never serves a customer, so it is never a reason to offer
   prepaid checkout: only 'production' does. Sandbox stays reachable through the owner payment lab,
   which writes to its own tables and never to orders. Migration 061 enforces the same rule in the
   database, so the gate cannot be bypassed by any route, job or script. */
export function customerCheckoutMode(env:Env=process.env):'production'|'disabled'{
 return checkoutMode(env)==='production'?'production':'disabled';
}

/* True only when a real customer may be offered a Cashfree prepaid payment. */
export const cashfreeCustomerCheckoutAvailable=(env:Env=process.env)=>customerCheckoutMode(env)==='production';


/* Cashfree order ids allow [A-Za-z0-9_-] up to 50 characters. Deriving it from our order id
   keeps it deterministic, so a retried setup reuses the same provider order instead of creating
   a second one for the same basket. */
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
export function providerOrderId(orderId:string){
 if(!UUID.test(orderId))throw Error('Order reference must be a UUID');
 return 'pt_'+orderId.toLowerCase().replaceAll('-','');
}
export function orderIdFromProvider(ref:unknown){
 if(typeof ref!=='string'||!/^pt_[0-9a-f]{32}$/.test(ref))return null;
 const s=ref.slice(3);
 return `${s.slice(0,8)}-${s.slice(8,12)}-${s.slice(12,16)}-${s.slice(16,20)}-${s.slice(20)}`;
}

/* One stable idempotency key per order and operation, so a retry after a timeout cannot charge
   or refund twice. */
export function idempotencyKey(orderId:string,operation:string){
 if(!UUID.test(orderId))throw Error('Invalid checkout reference');
 if(operation==='create')return orderId.toLowerCase();
 // Cashfree requires a UUID. Preserve every bit of each independent refund job.
 if(operation.startsWith('refund')&&UUID.test(operation.slice(6)))return operation.slice(6).toLowerCase();
 throw Error('Refund job UUID required');
}

/* Rupee string Cashfree expects, from integer paise. */
export function rupees(paise:number){
 if(!Number.isSafeInteger(paise)||paise<100||paise>100000000)
  throw Error('Order amount must be between ₹1 and ₹10,00,000 in integer paise');
 return (paise/100).toFixed(2);
}

export function returnUrl(origin:string,orderId:string){
 const base=origin.replace(/\/+$/,'');
 if(!/^https?:\/\/[^\s/]+$/.test(base))throw Error('APP_ORIGIN must be an absolute origin');
 return `${base}/api/payments/cashfree/return?order=${encodeURIComponent(orderId)}`;
}
export function notifyUrl(origin:string){
 const base=origin.replace(/\/+$/,'');
 if(!/^https?:\/\/[^\s/]+$/.test(base))throw Error('APP_ORIGIN must be an absolute origin');
 return `${base}/api/payments/cashfree/webhook`;
}

/* Cashfree's customer_details are mandatory. Phone is the only one it validates strictly. */
export function customerDetails(orderId:string,mobile:string,name?:string,email?:string){
 const phone=(mobile||'').replace(/\D+/g,'').slice(-10);
 if(!/^[6-9]\d{9}$/.test(phone))throw Error('A 10-digit Indian mobile number is required for online payment');
 const details:Record<string,string>={customer_id:providerOrderId(orderId),customer_phone:phone};
 const cleanName=(name??'').trim().slice(0,100);
 if(cleanName)details.customer_name=cleanName;
 const cleanEmail=(email??'').trim().slice(0,120);
 if(/^[^@\s]+@[^@\s.]+\.[^@\s]+$/.test(cleanEmail))details.customer_email=cleanEmail;
 return details;
}

/* The shape we accept back from "create order". A session id we cannot use is a failure, not a
   half-success: the caller must not store a gateway order it cannot complete. */
export type CreatedOrder={providerOrderId:string;paymentSessionId:string};
export function amountToPaise(value:unknown){
 if(typeof value!=='string'&&typeof value!=='number')return null;
 const text=String(value);
 if(!/^\d{1,8}(\.\d{1,2})?$/.test(text))return null;
 const [whole,fraction='']=text.split('.');
 return Number(whole)*100+Number(fraction.padEnd(2,'0'));
}

export function readCreatedOrder(raw:unknown,expectedId:string,expectedPaise:number):CreatedOrder{
 if(!raw||typeof raw!=='object')throw Error('Unexpected Cashfree response');
 const o=raw as Record<string,unknown>;
 if(o.order_id!==expectedId)throw Error('Cashfree returned a different order reference');
 if(o.order_currency!=='INR')throw Error('Cashfree order currency mismatch');
 if(amountToPaise(o.order_amount)!==expectedPaise)throw Error('Cashfree order amount mismatch');
 if(typeof o.payment_session_id!=='string'||o.payment_session_id.length<20||o.payment_session_id.length>512)
  throw Error('Cashfree did not return a usable payment session');
 return {providerOrderId:expectedId,paymentSessionId:o.payment_session_id};
}

/* What the customer should be shown, derived only from provider state. 'paid' is never inferred
   from a return-URL visit; it comes from validated order + payment evidence. */
export type PaymentView='paid'|'pending'|'failed';
export function paymentView(orderStatus:unknown,payments:unknown):PaymentView{
 if(orderStatus==='PAID')return 'paid';
 const list=Array.isArray(payments)?payments:[];
 const statuses=list.map(p=>(p&&typeof p==='object'?(p as Record<string,unknown>).payment_status:null));
 if(statuses.includes('SUCCESS'))return 'paid';
 if(statuses.includes('PENDING'))return 'pending';
 if(orderStatus==='EXPIRED'||orderStatus==='TERMINATED')return 'failed';
 // ACTIVE with a failed or abandoned attempt means the customer can try again; ACTIVE with no
 // attempt at all means they have not paid yet.
 if(statuses.includes('FAILED')||statuses.includes('USER_DROPPED')||statuses.includes('CANCELLED'))return 'failed';
 return 'pending';
}

/* Webhook envelope. Only a successful payment moves money in our ledger; everything else is
   acknowledged and ignored so Cashfree stops retrying it. */
export type WebhookOutcome=
 |{kind:'paid';orderId:string;providerOrderId:string;paymentId:string;paise:number;eventId:string}
 |{kind:'ignored';reason:string};

export function readWebhook(body:unknown,eventIdHeader?:string|null):WebhookOutcome{
 if(!body||typeof body!=='object')return {kind:'ignored',reason:'malformed body'};
 const b=body as {type?:unknown;data?:{order?:Record<string,unknown>;payment?:Record<string,unknown>}};
 if(b.type!=='PAYMENT_SUCCESS_WEBHOOK')return {kind:'ignored',reason:'not a success event: '+String(b.type)};
 const payment=b.data?.payment??{};
 const order=b.data?.order??{};
 if(payment.payment_status!=='SUCCESS')return {kind:'ignored',reason:'payment not successful'};
 if(payment.payment_currency!=='INR')return {kind:'ignored',reason:'non-INR payment'};
 const providerRef=order.order_id;
 const orderId=orderIdFromProvider(providerRef);
 if(!orderId)return {kind:'ignored',reason:'unknown order reference'};
 const amount=String(payment.payment_amount??'');
 if(!/^\d{1,8}(\.\d{1,2})?$/.test(amount))return {kind:'ignored',reason:'invalid amount'};
 const [whole,frac='']=amount.split('.');
 const paise=Number(whole)*100+Number(frac.padEnd(2,'0'));
 const paymentId=payment.cf_payment_id;
 if((typeof paymentId!=='string'&&typeof paymentId!=='number')||!/^\d{1,40}$/.test(String(paymentId)))
  return {kind:'ignored',reason:'invalid payment identifier'};
 return {kind:'paid',orderId,providerOrderId:String(providerRef),paymentId:String(paymentId),paise,
  eventId:(eventIdHeader&&eventIdHeader.length<=120?eventIdHeader:'cf:'+String(paymentId))};
}
