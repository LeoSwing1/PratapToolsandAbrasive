import test from 'node:test';
const REFUND_JOB='3f2a9c10-7b4e-4d2a-9f31-5c8e2d6a1b04';
import assert from 'node:assert/strict';
import {readFileSync,readdirSync} from 'node:fs';
import {join} from 'node:path';
import {createHmac} from 'node:crypto';
import {checkoutMode,cashfreeCredentials,cashfreeCheckoutAvailable,providerOrderId,orderIdFromProvider,
 idempotencyKey,rupees,returnUrl,notifyUrl,customerDetails,readCreatedOrder,paymentView,readWebhook}
 from '../src/lib/cashfree-checkout-core.ts';
import {cashfreeCheckout} from '../src/lib/cashfree-checkout.ts';
import {verifyCashfreeSignature} from '../src/lib/cashfree-verification.ts';
import {prepaidAvailable} from '../src/lib/cashfree-lab-core.ts';

/* The adapter takes an injectable fetch, so the whole protocol is exercised against fixtures.
   These are fixtures, not a live Cashfree connection: nothing here proves the sandbox responds. */

const ORDER='3f2a91c2-5d4b-4e1a-9c7d-1a2b3c4d5e6f';
const REF='pt_3f2a91c25d4b4e1a9c7d1a2b3c4d5e6f';
const SANDBOX={CASHFREE_CHECKOUT_ENABLED:'true',CASHFREE_SANDBOX_CLIENT_ID:'TESTfixture',
 CASHFREE_SANDBOX_CLIENT_SECRET:'cfsk_fixture_secret_value',NODE_ENV:'test'};

const ok=body=>({ok:true,status:200,json:async()=>body});
function recorder(responses){
 const calls=[];
 const fetcher=async(url,init)=>{calls.push({url,init});
  const next=responses.shift();
  if(!next)throw Error('unexpected call to '+url);
  return next;};
 return {calls,fetcher};
}

test('production money stays off until both switches are set',()=>{
 assert.equal(checkoutMode({}),'disabled');
 assert.equal(checkoutMode({...SANDBOX,CASHFREE_CHECKOUT_ENABLED:'false'}),'disabled');
 assert.equal(checkoutMode(SANDBOX),'sandbox');
 // a production deployment never silently uses sandbox money
 assert.equal(checkoutMode({...SANDBOX,NODE_ENV:'production'}),'disabled');
 assert.equal(checkoutMode({...SANDBOX,VERCEL_ENV:'production'}),'disabled');
 // live credentials alone are not enough; approval must be explicit
 const live={...SANDBOX,CASHFREE_CLIENT_ID:'live_id',CASHFREE_CLIENT_SECRET:'live_secret'};
 assert.equal(checkoutMode(live),'sandbox');
 assert.equal(checkoutMode({...live,CASHFREE_PRODUCTION_APPROVED:'true'}),'production');
 // placeholder credentials are not credentials
 assert.equal(checkoutMode({...SANDBOX,CASHFREE_SANDBOX_CLIENT_SECRET:'0000000000'}),'disabled');
 assert.equal(cashfreeCredentials(SANDBOX).root,'https://sandbox.cashfree.com/pg');
 assert.equal(cashfreeCredentials({...SANDBOX,CASHFREE_CLIENT_ID:'l',CASHFREE_CLIENT_SECRET:'s',
  CASHFREE_PRODUCTION_APPROVED:'true'}).root,'https://api.cashfree.com/pg');
});

test('Razorpay credentials can no longer enable prepaid checkout',()=>{
 const razor={RAZORPAY_KEY_ID:'k',RAZORPAY_KEY_SECRET:'s',RAZORPAY_WEBHOOK_SECRET:'w'};
 assert.equal(prepaidAvailable({...razor,CHECKOUT_PREPAID_PROVIDER:'cashfree'}),false,
  'Cashfree selected but unconfigured must block prepaid, not use Razorpay');
 // Master 34 audit correction: sandbox credentials must NOT make prepaid available to a
 // customer. They previously did, so a sandbox run reached place_order_v3 and allocated stock.
 assert.equal(prepaidAvailable({...razor,CHECKOUT_PREPAID_PROVIDER:'cashfree',...SANDBOX}),false,
  'A sandbox environment must never offer prepaid checkout to a customer');
 assert.equal(prepaidAvailable({...razor,CHECKOUT_PREPAID_PROVIDER:'cashfree',CASHFREE_CHECKOUT_ENABLED:'true',CASHFREE_CLIENT_ID:'live',CASHFREE_CLIENT_SECRET:'live',CASHFREE_PRODUCTION_APPROVED:'true'}),true,
  'Approved production credentials do make it available');
 // Razorpay was removed from the platform in Master 37. Its credentials, its provider name and
 // its sandbox combination must now all leave prepaid checkout unavailable rather than
 // selecting a provider this codebase no longer contains.
 assert.equal(prepaidAvailable({...razor,CHECKOUT_PREPAID_PROVIDER:'razorpay',...SANDBOX}),false);
 assert.equal(prepaidAvailable(razor),false,'Bare Razorpay credentials must not enable checkout');
 assert.equal(prepaidAvailable({...razor,CHECKOUT_PREPAID_PROVIDER:'razorpay'}),false);
 assert.equal(cashfreeCheckoutAvailable(SANDBOX),true);
});

test('provider order references are deterministic and reversible',()=>{
 assert.equal(providerOrderId(ORDER),REF);
 assert.equal(providerOrderId(ORDER),providerOrderId(ORDER));      // a retry reuses one order
 assert.equal(orderIdFromProvider(REF),ORDER);
 assert.equal(orderIdFromProvider('pt_short'),null);
 assert.equal(orderIdFromProvider(42),null);
 assert.throws(()=>providerOrderId('not-a-uuid'),/UUID/);
 assert.ok(REF.length<=50,'Cashfree allows at most 50 characters');
 assert.equal(idempotencyKey(ORDER,'create'),idempotencyKey(ORDER,'create'));
 assert.notEqual(idempotencyKey(ORDER,'create'),idempotencyKey(ORDER,'refund'+REFUND_JOB));
});

test('amounts convert exactly and refuse impossible values',()=>{
 assert.equal(rupees(319900),'3199.00');
 assert.equal(rupees(100),'1.00');
 assert.equal(rupees(99999),'999.99');
 for(const bad of [0,99,1.5,-100,Number.MAX_SAFE_INTEGER])assert.throws(()=>rupees(bad));
});

test('return and notify URLs are absolute and carry the order',()=>{
 assert.equal(returnUrl('https://shop.example/','0f8f'+ORDER.slice(4)),
  'https://shop.example/api/payments/cashfree/return?order=0f8f91c2-5d4b-4e1a-9c7d-1a2b3c4d5e6f');
 assert.equal(notifyUrl('https://shop.example'),'https://shop.example/api/payments/cashfree/webhook');
 assert.throws(()=>returnUrl('not a url',ORDER),/absolute origin/);
});

test('customer details require a real Indian mobile and drop junk',()=>{
 const d=customerDetails(ORDER,'+91 98718 45632','Rohit Sharma','rohit@example.com');
 assert.equal(d.customer_phone,'9871845632');
 assert.equal(d.customer_id,REF);
 assert.equal(d.customer_email,'rohit@example.com');
 assert.equal(customerDetails(ORDER,'9871845632','R','not-an-email').customer_email,undefined);
 assert.throws(()=>customerDetails(ORDER,'12345'),/mobile/);
});

test('create order sends the documented request and validates what comes back',async()=>{
 const {calls,fetcher}=recorder([ok({order_id:REF,order_amount:3199,order_currency:'INR',
  payment_session_id:'session_'+'x'.repeat(40),order_status:'ACTIVE'})]);
 const client=cashfreeCheckout(SANDBOX,fetcher);
 const created=await client.createOrder({orderId:ORDER,paise:319900,mobile:'9871845632',
  name:'Rohit',email:'r@example.com',origin:'https://shop.example'});
 assert.equal(created.providerOrderId,REF);
 assert.match(created.paymentSessionId,/^session_/);

 const [call]=calls;
 assert.equal(call.url,'https://sandbox.cashfree.com/pg/orders');
 assert.equal(call.init.method,'POST');
 assert.equal(call.init.headers['x-client-id'],'TESTfixture');
 assert.equal(call.init.headers['x-api-version'],'2025-01-01');
 assert.equal(call.init.headers['x-idempotency-key'],idempotencyKey(ORDER,'create'));
 assert.equal(call.init.redirect,'error');
 const body=JSON.parse(call.init.body);
 assert.equal(body.order_id,REF);
 assert.equal(body.order_amount,'3199.00');
 assert.equal(body.order_currency,'INR');
 assert.equal(body.order_meta.return_url,returnUrl('https://shop.example',ORDER));
 assert.equal(body.order_meta.notify_url,notifyUrl('https://shop.example'));
});

test('a mismatched or unusable create response is rejected, never stored',()=>{
 const good={order_id:REF,order_amount:3199,order_currency:'INR',payment_session_id:'s'.repeat(30)};
 assert.doesNotThrow(()=>readCreatedOrder(good,REF,319900));
 assert.throws(()=>readCreatedOrder({...good,order_id:'pt_other'},REF,319900),/different order/);
 assert.throws(()=>readCreatedOrder({...good,order_amount:2999},REF,319900),/amount mismatch/);
 assert.throws(()=>readCreatedOrder({...good,order_currency:'USD'},REF,319900),/currency mismatch/);
 assert.throws(()=>readCreatedOrder({...good,payment_session_id:'short'},REF,319900),/usable payment session/);
 assert.throws(()=>readCreatedOrder(null,REF,319900),/Unexpected/);
});

test('a provider error surfaces instead of being treated as success',async()=>{
 const {fetcher}=recorder([{ok:false,status:409,json:async()=>({message:'order_id already exists'})}]);
 await assert.rejects(()=>cashfreeCheckout(SANDBOX,fetcher).createOrder(
  {orderId:ORDER,paise:319900,mobile:'9871845632',origin:'https://shop.example'}),/HTTP 409/);
});

test('an existing unpaid order resumes its session rather than creating a second order',async()=>{
 const {calls,fetcher}=recorder([ok({order_id:REF,order_amount:3199,order_currency:'INR',
  order_status:'ACTIVE',payment_session_id:'s'.repeat(30)})]);
 const resumed=await cashfreeCheckout(SANDBOX,fetcher).session(ORDER,319900);
 assert.equal(resumed.paymentSessionId,'s'.repeat(30));
 assert.equal(calls[0].init.method,'GET');
 // a paid or expired order yields no session to resume
 const {fetcher:f2}=recorder([ok({order_id:REF,order_status:'PAID',order_amount:3199,order_currency:'INR'})]);
 assert.equal(await cashfreeCheckout(SANDBOX,f2).session(ORDER,319900),null);
});

test('evidence is read from order and payments together before any capture',async()=>{
 const {calls,fetcher}=recorder([
  ok({order_id:REF,order_status:'PAID',order_amount:3199,order_currency:'INR'}),
  ok([{order_id:REF,payment_status:'SUCCESS',payment_amount:3199,payment_currency:'INR',cf_payment_id:'778899'}])
 ]);
 const {result}=await cashfreeCheckout(SANDBOX,fetcher).evidence(ORDER,319900);
 assert.equal(result.status,'verified-sandbox');
 assert.equal(result.paymentId,'778899');
 assert.deepEqual(calls.map(c=>c.url),[
  'https://sandbox.cashfree.com/pg/orders/'+REF,
  'https://sandbox.cashfree.com/pg/orders/'+REF+'/payments']);
});

test('evidence that disagrees with the order is refused',async()=>{
 const cases=[
  [ok({order_id:REF,order_status:'PAID',order_amount:2999,order_currency:'INR'}),ok([])],          // wrong amount
  [ok({order_id:REF,order_status:'ACTIVE',order_amount:3199,order_currency:'INR'}),
   ok([{order_id:REF,payment_status:'SUCCESS',payment_amount:3199,payment_currency:'INR',cf_payment_id:'1'}])], // paid without PAID
  [ok({order_id:REF,order_status:'PAID',order_amount:3199,order_currency:'INR'}),
   ok([{order_id:REF,payment_status:'SUCCESS',payment_amount:3199,payment_currency:'INR',cf_payment_id:'1'},
       {order_id:REF,payment_status:'SUCCESS',payment_amount:3199,payment_currency:'INR',cf_payment_id:'2'}])]  // ambiguous
 ];
 for(const responses of cases){
  const {fetcher}=recorder(responses);
  await assert.rejects(()=>cashfreeCheckout(SANDBOX,fetcher).evidence(ORDER,319900));
 }
});

test('customer-facing status never reports paid without success evidence',()=>{
 assert.equal(paymentView('PAID',[]),'paid');
 assert.equal(paymentView('ACTIVE',[{payment_status:'SUCCESS'}]),'paid');
 assert.equal(paymentView('ACTIVE',[{payment_status:'PENDING'}]),'pending');
 assert.equal(paymentView('ACTIVE',[]),'pending');
 assert.equal(paymentView('ACTIVE',[{payment_status:'FAILED'}]),'failed');
 assert.equal(paymentView('ACTIVE',[{payment_status:'USER_DROPPED'}]),'failed');
 assert.equal(paymentView('EXPIRED',[]),'failed');
 assert.equal(paymentView(undefined,null),'pending');
});

test('webhook signature is checked over the raw bytes',()=>{
 const secret='cfsk_fixture_secret_value',timestamp='1766000000';
 const raw=Buffer.from(JSON.stringify({type:'PAYMENT_SUCCESS_WEBHOOK'}),'utf8');
 const good=createHmac('sha256',secret).update(timestamp).update(raw).digest('base64');
 assert.equal(verifyCashfreeSignature(raw,timestamp,good,secret),true);
 assert.equal(verifyCashfreeSignature(Buffer.from(raw.toString()+' '),timestamp,good,secret),false);
 assert.equal(verifyCashfreeSignature(raw,'1766000001',good,secret),false);
 assert.equal(verifyCashfreeSignature(raw,timestamp,good,'other-secret'),false);
 assert.equal(verifyCashfreeSignature(raw,timestamp,'not-base64',secret),false);
});

test('only a successful INR payment webhook is actionable',()=>{
 const paid={type:'PAYMENT_SUCCESS_WEBHOOK',data:{order:{order_id:REF},
  payment:{payment_status:'SUCCESS',payment_currency:'INR',payment_amount:3199,cf_payment_id:'778899'}}};
 const out=readWebhook(paid,'attempt-7');
 assert.deepEqual(out,{kind:'paid',orderId:ORDER,providerOrderId:REF,paymentId:'778899',
  paise:319900,eventId:'attempt-7'});
 // without an attempt header the payment id keys idempotency instead
 assert.equal(readWebhook(paid,null).eventId,'cf:778899');

 const ignored=[
  {...paid,type:'PAYMENT_FAILED_WEBHOOK'},
  {...paid,data:{...paid.data,payment:{...paid.data.payment,payment_status:'FAILED'}}},
  {...paid,data:{...paid.data,payment:{...paid.data.payment,payment_currency:'USD'}}},
  {...paid,data:{...paid.data,order:{order_id:'unknown_ref'}}},
  {...paid,data:{...paid.data,payment:{...paid.data.payment,payment_amount:'abc'}}},
  {...paid,data:{...paid.data,payment:{...paid.data.payment,cf_payment_id:{}}}},
  null,'string'
 ];
 for(const body of ignored)assert.equal(readWebhook(body).kind,'ignored',JSON.stringify(body)?.slice(0,60));
});

test('refunds are idempotent per reference and sent as rupees',async()=>{
 const {calls,fetcher}=recorder([ok({refund_id:REFUND_JOB,refund_status:'PENDING'})]);
 await cashfreeCheckout(SANDBOX,fetcher).refund({orderId:ORDER,paise:50000,reference:REFUND_JOB,note:'Return approved'});
 const body=JSON.parse(calls[0].init.body);
 assert.equal(calls[0].url,'https://sandbox.cashfree.com/pg/orders/'+REF+'/refunds');
 assert.equal(body.refund_amount,500);
 assert.equal(body.refund_id,REFUND_JOB,'the refund job uuid is the idempotency key');
 assert.equal(calls[0].init.headers['x-idempotency-key'],idempotencyKey(ORDER,'refund'+REFUND_JOB));
});

test('the webhook route verifies, re-reads and captures through the shared RPC',()=>{
 const route=readFileSync('src/app/api/payments/cashfree/webhook/route.ts','utf8');
 assert.match(route,/verifyCashfreeSignature\(raw,timestamp,signature,credentials\.secret\)/);
 assert.match(route,/return new Response\(null,\{status:401\}\)/);
 // the notification is not treated as proof
 assert.match(route,/cashfreeCheckout\(\)\.evidence\(outcome\.orderId/);
 assert.match(route,/result\.paymentId!==outcome\.paymentId/);
 assert.match(route,/rpc\('capture_order'/);
 assert.match(route,/eid:'cashfree:'\+outcome\.eventId/);
});

test('the return URL proves nothing by itself and is access controlled',()=>{
 const route=readFileSync('src/app/api/payments/cashfree/return/route.ts','utf8');
 assert.match(route,/accessibleOrder\(orderId\)/);
 assert.match(route,/evidence\(orderId,Number\(owned\.total_paise\)\)/);
 assert.match(route,/rpc\('capture_order'/);
 const screen=readFileSync('src/app/order/[id]/payment/page.tsx','utf8');
 // the screen renders stored order state, not the query string
 assert.match(screen,/const paid=order\.payment_status==='paid'/);
 assert.match(screen,/view:'paid'\|'pending'\|'failed'=paid\?'paid'/);
});

test('checkout picks the provider server-side and the client follows it',()=>{
 const api=readFileSync('src/app/api/checkout/route.ts','utf8');
 assert.match(api,/const provider=selectedPrepaidProvider\(\)/);
 assert.match(api,/provider==='cashfree'/);
 assert.match(api,/cashfreeCheckout\(\)\.session\(oid/);
 const client=readFileSync('src/app/checkout/page.tsx','utf8');
 assert.match(client,/d\.provider==='cashfree'/);
 assert.match(client,/sdk\.cashfree\.com\/js\/v3\/cashfree\.js/);
 assert.match(client,/paymentSessionId:d\.paymentSessionId/);
 // no payment SDK is fetched for a cash-on-delivery checkout
 assert.doesNotMatch(client,/if\(method==='prepaid'&&!window\.Razorpay\)/);
});

test('the server adapter is never imported into a client bundle',()=>{
 const walk=(dir,out=[])=>{
  for(const e of readdirSync(dir,{withFileTypes:true})){
   const full=join(dir,e.name);
   if(e.isDirectory())walk(full,out);
   else if(/\.tsx?$/.test(e.name))out.push(full);
  }
  return out;
 };
 const offenders=walk('src').filter(f=>{
  const src=readFileSync(f,'utf8');
  return /^['"]use client['"]/.test(src.trimStart())&&/from '[^']*cashfree-checkout'/.test(src);
 });
 assert.deepEqual(offenders,[],'cashfree-checkout must stay server-side');
});

test('UUID idempotency keys retain distinct refund suffixes and previews fail closed',()=>{
 assert.equal(idempotencyKey(ORDER,'create'),ORDER);
 assert.equal(idempotencyKey(ORDER,'refund'+REFUND_JOB),REFUND_JOB);
 assert.notEqual(idempotencyKey(ORDER,'refund'+REFUND_JOB.slice(0,-1)+'1'),REFUND_JOB);
 const live={CASHFREE_CLIENT_ID:'fixture',CASHFREE_CLIENT_SECRET:'fixture',CASHFREE_CHECKOUT_ENABLED:'true',CASHFREE_PRODUCTION_APPROVED:'true'};
 assert.equal(checkoutMode({...live,VERCEL_ENV:'preview'}),'disabled');
 assert.equal(checkoutMode({...live,PT_PRIVATE_PREVIEW:'true'}),'disabled');
});
