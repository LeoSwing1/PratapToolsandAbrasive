/* Pure Cashfree reconciliation and refund rules. No network, no database, no secrets, so every
   rule here is unit-tested directly against provider-shaped fixtures.

   Razorpay was removed from this platform; Cashfree is the only payment provider. The two APIs
   differ in ways that matter to money:

     - Cashfree states amounts as rupee decimals, not integer paise, so every amount crosses into
       our ledger through `amountToPaise`, which refuses anything that is not a clean 2-decimal
       figure rather than rounding a float.
     - Cashfree refunds are raised against the ORDER, not the payment, and the merchant supplies
       `refund_id`. We use the refund job's own uuid, which makes the call idempotent: a retry
       after an uncertain outcome returns the original refund instead of moving money twice.
     - Cashfree payments carry no `amount_refunded`, so the refunded figure is summed from the
       order's own refund list rather than read from one field. */

import {amountToPaise} from './cashfree-checkout-core.ts';

export type RefundState='pending'|'processed'|'failed';

/* SUCCESS is the only terminal success. ONHOLD and PENDING are still in flight and must never be
   reported as money returned. CANCELLED is a provider refusal: terminal, and never a success. */
const REFUND_STATES:Record<string,RefundState>={SUCCESS:'processed',PENDING:'pending',ONHOLD:'pending',PENDING_APPROVAL:'pending',REJECTED:'failed',CANCELLED:'failed'};

function paiseOrThrow(value:unknown,label:string){const p=amountToPaise(value);if(p===null)throw Error(label+' is not a valid amount');return p;}

/* The refund job id is the idempotency key. Cashfree accepts up to 40 characters; a uuid is 36. */
export function cashfreeRefundRequest(job:{id:string;amount_paise:number|string}){
 const paise=Number(job.amount_paise);
 if(!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(job.id))throw Error('Invalid refund job reference');
 if(!Number.isSafeInteger(paise)||paise<100)throw Error('Invalid refund amount');
 return {refund_id:job.id,refund_amount:Number((paise/100).toFixed(2)),refund_note:'Approved refund'};
}

/* Reads a refund back from Cashfree. Every identity field is checked against the job we hold, so a
   mismatched or replayed response cannot close out a different refund. */
export function readCashfreeRefund(raw:unknown,job:{id:string;amount_paise:number|string;provider_id?:string|null}){
 if(!raw||typeof raw!=='object')throw Error('Refund response missing');
 const r=raw as Record<string,unknown>;
 const state=REFUND_STATES[String(r.refund_status??'')];
 const id=r.cf_refund_id==null?'':String(r.cf_refund_id);
 if(r.refund_id!==job.id)throw Error('Refund reference mismatch');
 if(r.refund_currency!=='INR')throw Error('Refund currency mismatch');
 if(paiseOrThrow(r.refund_amount,'Refund amount')!==Number(job.amount_paise))throw Error('Refund amount mismatch');
 if(!/^[A-Za-z0-9_-]{1,64}$/.test(id))throw Error('Refund identifier missing');
 if(job.provider_id&&id!==job.provider_id)throw Error('Refund identifier changed');
 if(!Object.hasOwn(REFUND_STATES,String(r.refund_status)))throw Error('Unrecognised refund status');
 return {id,status:state};
}

/* Capture evidence for the finance ledger. `payments` and `refunds` are the provider's own lists
   for the order. Fees and tax are deliberately null: Cashfree does not return them on these
   endpoints, and an invented fee would corrupt the reconciliation. */
export function readCashfreePayment(payments:unknown,refunds:unknown,order:{gateway_payment_id:string;gateway_order_id:string;total_paise:number|string}){
 if(!Array.isArray(payments))throw Error('Payment evidence missing');
 const expected=Number(order.total_paise);
 const success=payments.filter(p=>p&&typeof p==='object'&&(p as Record<string,unknown>).payment_status==='SUCCESS');
 if(success.length!==1)throw Error('Ambiguous successful payment evidence');
 const p=success[0] as Record<string,unknown>;
 if(String(p.cf_payment_id??'')!==order.gateway_payment_id)throw Error('Payment identity mismatch');
 if(p.order_id!==order.gateway_order_id)throw Error('Payment order mismatch');
 if(p.payment_currency!=='INR')throw Error('Payment currency mismatch');
 if(paiseOrThrow(p.payment_amount,'Payment amount')!==expected)throw Error('Payment amount mismatch');
 /* A missing refund list means "not fetched", which is not the same as "nothing refunded". */
 if(!Array.isArray(refunds))throw Error('Refund evidence missing');
 let refunded=0;
 const seen=new Set<string>();
 for(const row of refunds){
  if(!row||typeof row!=='object')throw Error('Malformed refund evidence');
  const x=row as Record<string,unknown>;
  if(x.order_id!==order.gateway_order_id||String(x.cf_payment_id??'')!==order.gateway_payment_id)throw Error('Refund capture mismatch');
  if(!Object.hasOwn(REFUND_STATES,String(x.refund_status)))throw Error('Unknown refund status');
  const ref=String(x.cf_refund_id??'');
  if(!ref||seen.has(ref))throw Error('Missing or duplicate refund evidence');
  seen.add(ref);
  if(REFUND_STATES[String(x.refund_status)]!=='processed')continue;
  if(x.refund_currency!=='INR')throw Error('Refund currency mismatch');
  refunded+=paiseOrThrow(x.refund_amount,'Refund amount');
 }
 if(refunded>expected)throw Error('Refund exceeds capture');
 return {payment_id:order.gateway_payment_id,captured_paise:expected,refunded_paise:refunded,fee_paise:null,tax_paise:null,provider_status:refunded===expected?'refunded':refunded>0?'partially_refunded':'captured'};
}

/* Reconcile an order that we believe is unpaid against the provider's own record. Returns the
   capture arguments only when exactly one successful payment for the exact amount exists. */
export function cashfreeCapture(payments:unknown,order:{gateway_order_id:string;total_paise:number|string}){
 if(!Array.isArray(payments))return null;
 const expected=Number(order.total_paise);
 if(payments.filter(p=>p?.payment_status==='SUCCESS').length!==1)return null;
 const success=payments.filter(p=>{
  if(!p||typeof p!=='object')return false;
  const x=p as Record<string,unknown>;
  return x.payment_status==='SUCCESS'&&x.payment_currency==='INR'&&x.order_id===order.gateway_order_id&&amountToPaise(x.payment_amount)===expected;
 }) as Record<string,unknown>[];
 if(success.length!==1)return null;
 const id=String(success[0].cf_payment_id??'');
 if(!/^[0-9]{1,40}$/.test(id))return null;
 return {gid:order.gateway_order_id,pid:id,amount:expected,eid:'reconcile:'+id};
}

type Capture={gateway_order_id:string;gateway_payment_id:string;total_paise:number|string};
type Job={id:string;amount_paise:number|string;provider_id?:string|null};

export function refundEvidence(raw:unknown,job:Job,order:Capture){
 const row=raw as Record<string,unknown>|null;
 if(row?.order_id!==order.gateway_order_id || String(row?.cf_payment_id??'')!==order.gateway_payment_id)
  throw Error('Refund capture mismatch');
 return readCashfreeRefund(raw,job);
}

// An existing request is read back. Other pending requests still consume refundable value.
export function planRefund(payments:unknown,refunds:unknown,order:Capture,job:Job){
 const ledger=readCashfreePayment(payments,refunds,order);
 if(!Array.isArray(refunds))throw Error('Missing refund evidence');
 const prior=refunds.filter(r=>r.refund_id===job.id);
 if(prior.length>1)throw Error('Ambiguous refund reference');
 if(prior.length===1){refundEvidence(prior[0],job,order);return prior[0];}
 cashfreeRefundRequest(job);
 let remaining=ledger.captured_paise-ledger.refunded_paise;
 for(const row of refunds){
  if(REFUND_STATES[row.refund_status]!=='pending')continue;
  if(row.refund_currency!=='INR')throw Error('Pending refund currency mismatch');
  remaining-=paiseOrThrow(row.refund_amount,'Pending refund amount');
 }
 if(Number(job.amount_paise)>remaining)throw Error('Refund exceeds remaining capture');
 return null;
}
