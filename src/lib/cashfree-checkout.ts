/* Not marked `server-only`: the sibling sandbox adapter is not either, and the marker makes the
   module unimportable by the test runner, which is where the whole protocol is exercised against
   fixtures. Safety is kept by construction instead — no secret is read at import time, every
   credential comes from the `env` argument per call, and tests/cashfree-checkout.test.mjs fails
   if any client component imports this module. */
import {cashfreeCredentials,readCreatedOrder,rupees,providerOrderId,idempotencyKey,customerDetails,
 returnUrl,notifyUrl,CASHFREE_API_VERSION,type Env,type CreatedOrder} from './cashfree-checkout-core.ts';
import {validateCashfreeEvidence} from './cashfree-verification.ts';
import {cashfreeRefundRequest} from './cashfree-reconciliation-core.ts';

/* Cashfree customer checkout adapter.

   `fetcher` is injectable so the whole protocol — headers, body shape, idempotency, error
   handling and response validation — is exercised against fixtures in tests without a network.
   Credentials are read per call from `env`, never captured at import time.

   Nothing here writes to the commerce database. Callers decide what to persist, and an order is
   only ever marked paid through the existing capture_order RPC with validated evidence. */

export type CashfreeClient=ReturnType<typeof cashfreeCheckout>;

export function cashfreeCheckout(env:Env=process.env,fetcher:typeof fetch=fetch){
 /* A private preview build must never reach a real payment provider, even with valid credentials
    in the environment. This is the same refusal the removed Razorpay adapter carried, kept here
    because this is now the only provider adapter on the customer path. */
 if(env.PT_PRIVATE_PREVIEW==='true')throw Error('Payment providers are disabled in private preview');
 const credentials=cashfreeCredentials(env);
 if(!credentials)throw Error('Cashfree checkout is not enabled for this deployment');

 async function call(path:string,init:{body?:object;idempotency?:string}={}){
  const response=await fetcher(credentials!.root+path,{
   method:init.body?'POST':'GET',
   headers:{
    'x-client-id':credentials!.id,
    'x-client-secret':credentials!.secret,
    'x-api-version':CASHFREE_API_VERSION,
    Accept:'application/json',
    ...(init.body?{'Content-Type':'application/json'}:{}),
    ...(init.idempotency?{'x-idempotency-key':init.idempotency}:{})
   },
   ...(init.body?{body:JSON.stringify(init.body)}:{}),
   cache:'no-store',redirect:'error',signal:AbortSignal.timeout(15000)
  });
  if(!response.ok){
   // The provider reference is always quotable, so an uncertain call can be inspected by hand.
   let detail='';
   try{const body=await response.json() as {message?:unknown};if(typeof body?.message==='string')detail=': '+body.message.slice(0,160)}catch{/* body is not JSON */}
   throw Error(`Cashfree ${credentials!.mode} HTTP ${response.status}${detail}`);
  }
  return response.json() as Promise<unknown>;
 }

 return {
  mode:credentials.mode,

  /* Creates (or re-creates idempotently) the provider order and returns its payment session. */
  async createOrder(opts:{orderId:string;paise:number;mobile:string;name?:string;email?:string;origin:string}):Promise<CreatedOrder>{
   const id=providerOrderId(opts.orderId);
   const raw=await call('/orders',{
    idempotency:idempotencyKey(opts.orderId,'create'),
    body:{
     order_id:id,
     order_amount:rupees(opts.paise),
     order_currency:'INR',
     customer_details:customerDetails(opts.orderId,opts.mobile,opts.name,opts.email),
     order_meta:{return_url:returnUrl(opts.origin,opts.orderId),notify_url:notifyUrl(opts.origin)},
     order_note:'Pratap Tools order '+opts.orderId.slice(0,8).toUpperCase()
    }
   });
   return readCreatedOrder(raw,id,opts.paise);
  },

  /* Order plus payment evidence, validated together. Throws when they disagree. */
  async evidence(orderId:string,paise:number){
   const id=providerOrderId(orderId);
   const [order,payments]=await Promise.all([call('/orders/'+id),call('/orders/'+id+'/payments')]);
   return {order,payments,result:validateCashfreeEvidence(order,payments,id,paise)};
  },

  /* Raw order and payment state, for the customer-facing pending/failed screens where evidence
     validation would throw rather than describe. */
  async state(orderId:string){
   const id=providerOrderId(orderId);
   const [order,payments]=await Promise.all([call('/orders/'+id),call('/orders/'+id+'/payments')]);
   const status=order&&typeof order==='object'?(order as Record<string,unknown>).order_status:null;
   return {orderStatus:status,payments};
  },

  /* The order's payment list on its own, for ledger reconciliation and for recovering an order we
     believe is unpaid. Unlike `evidence` this does not throw on a not-paid order: the caller
     decides what the absence of a capture means. */
  async payments(orderId:string){return call('/orders/'+providerOrderId(orderId)+'/payments');},

  /* Every refund raised against the order. Cashfree keeps no refunded total on the payment, so
     this list is the only honest source for how much has actually gone back. */
  async refunds(orderId:string){return call('/orders/'+providerOrderId(orderId)+'/refunds');},

  /* One refund, read back by the merchant reference we supplied (the refund job's uuid). This is
     how an uncertain refund is resolved without raising a second one. */
  async refundStatus(orderId:string,reference:string){
   return call('/orders/'+providerOrderId(orderId)+'/refunds/'+encodeURIComponent(reference.slice(0,40)));
  },

  /* Raising a refund is idempotent at the provider: `refund_id` is the job uuid, so a retry after a
     timeout returns the original refund rather than sending the money twice. */
  async refund(opts:{orderId:string;paise:number;reference:string;note?:string}){
   const id=providerOrderId(opts.orderId);
   const body=cashfreeRefundRequest({id:opts.reference,amount_paise:opts.paise});
   return call('/orders/'+id+'/refunds',{
    idempotency:idempotencyKey(opts.orderId,'refund'+opts.reference),
    body:{...body,refund_note:(opts.note??'Approved refund').slice(0,100)}
   });
  },

  /* The live payment session for an order that already exists at the provider. Re-creating the
     order would be rejected as a duplicate, so a customer returning to an unpaid order resumes
     the same provider order instead of getting a second one. */
  async session(orderId:string,paise:number):Promise<CreatedOrder|null>{
   const id=providerOrderId(orderId);
   const raw=await call('/orders/'+id) as Record<string,unknown>;
   if(raw?.order_status!=='ACTIVE')return null;
   try{return readCreatedOrder(raw,id,paise)}catch{return null}
  },

  async settlements(orderId:string){
   return call('/orders/'+providerOrderId(orderId)+'/settlements');
  }
 };
}
