import {test} from 'node:test';
import assert from 'node:assert/strict';
import {cashfreeRefundRequest,readCashfreeRefund,readCashfreePayment,cashfreeCapture} from '../src/lib/cashfree-reconciliation-core.ts';

const JOB={id:'3f2a9c10-7b4e-4d2a-9f31-5c8e2d6a1b04',order_id:'ord-1',amount_paise:250000};
const refund=(o={})=>({cf_payment_id:'5567788',cf_refund_id:'8812345',refund_id:JOB.id,order_id:'PT-ORD-1',refund_amount:2500.00,refund_currency:'INR',refund_status:'SUCCESS',...o});
const payment=(o={})=>({cf_payment_id:5567788,order_id:'PT-ORD-1',payment_status:'SUCCESS',payment_amount:2500.00,payment_currency:'INR',...o});
const ORDER={gateway_payment_id:'5567788',gateway_order_id:'PT-ORD-1',total_paise:250000};

test('refund request uses the job uuid as the idempotent provider reference', () => {
 assert.deepEqual(cashfreeRefundRequest(JOB),{refund_id:JOB.id,refund_amount:2500,refund_note:'Approved refund'});
});

test('refund request refuses a non-uuid reference or a sub-rupee amount', () => {
 assert.throws(()=>cashfreeRefundRequest({id:'refund-1',amount_paise:250000}),/reference/);
 assert.throws(()=>cashfreeRefundRequest({...JOB,amount_paise:99}),/amount/);
 assert.throws(()=>cashfreeRefundRequest({...JOB,amount_paise:1.5}),/amount/);
});

test('a successful refund reads back as processed', () => {
 assert.deepEqual(readCashfreeRefund(refund(),JOB),{id:'8812345',status:'processed'});
});

test('in-flight refunds are never reported as money returned', () => {
 assert.equal(readCashfreeRefund(refund({refund_status:'PENDING'}),JOB).status,'pending');
 assert.equal(readCashfreeRefund(refund({refund_status:'ONHOLD'}),JOB).status,'pending');
 assert.equal(readCashfreeRefund(refund({refund_status:'CANCELLED'}),JOB).status,'failed');
});

test('a refund for another job, amount or currency is refused', () => {
 assert.throws(()=>readCashfreeRefund(refund({refund_id:'0f2a9c10-7b4e-4d2a-9f31-5c8e2d6a1b04'}),JOB),/reference mismatch/);
 assert.throws(()=>readCashfreeRefund(refund({refund_amount:2400.00}),JOB),/amount mismatch/);
 assert.throws(()=>readCashfreeRefund(refund({refund_currency:'USD'}),JOB),/currency/);
 assert.throws(()=>readCashfreeRefund(refund({refund_status:'WHATEVER'}),JOB),/status/);
 assert.throws(()=>readCashfreeRefund(null,JOB),/missing/);
});

test('a refund whose provider identifier changed under us is refused', () => {
 assert.throws(()=>readCashfreeRefund(refund(),{...JOB,provider_id:'8899000'}),/changed/);
 assert.deepEqual(readCashfreeRefund(refund(),{...JOB,provider_id:'8812345'}),{id:'8812345',status:'processed'});
});

test('amounts are read as exact paise, never rounded from a float', () => {
 assert.throws(()=>readCashfreeRefund(refund({refund_amount:2500.004}),JOB),/valid amount/);
 assert.throws(()=>readCashfreeRefund(refund({refund_amount:'2,500.00'}),JOB),/valid amount/);
 assert.deepEqual(readCashfreeRefund(refund({refund_amount:'2500.00'}),JOB),{id:'8812345',status:'processed'});
});

test('ledger row reports the capture with no invented fee or tax', () => {
 assert.deepEqual(readCashfreePayment([payment()],[],ORDER),
  {payment_id:'5567788',captured_paise:250000,refunded_paise:0,fee_paise:null,tax_paise:null,provider_status:'captured'});
});

test('refunded total is summed from successful refunds only', () => {
 const rows=[refund({refund_amount:500.00}),refund({cf_refund_id:"8812346",refund_amount:300.00,refund_status:'PENDING'}),refund({cf_refund_id:"8812347",refund_amount:200.00,refund_status:'CANCELLED'})];
 const row=readCashfreePayment([payment()],rows,ORDER);
 assert.equal(row.refunded_paise,50000);
 assert.equal(row.provider_status,'partially_refunded');
 assert.equal(readCashfreePayment([payment()],[refund({refund_amount:2500.00})],ORDER).provider_status,'refunded');
});

test('a missing refund list is unknown, not zero', () => {
 assert.throws(()=>readCashfreePayment([payment()],undefined,ORDER),/Refund evidence missing/);
 assert.throws(()=>readCashfreePayment(undefined,[],ORDER),/Payment evidence missing/);
});

test('ledger refuses mismatched or ambiguous payment evidence', () => {
 assert.throws(()=>readCashfreePayment([payment({cf_payment_id:999})],[],ORDER),/identity/);
 assert.throws(()=>readCashfreePayment([payment({order_id:'PT-ORD-9'})],[],ORDER),/order mismatch/);
 assert.throws(()=>readCashfreePayment([payment({payment_amount:2400})],[],ORDER),/amount mismatch/);
 assert.throws(()=>readCashfreePayment([payment({payment_currency:'USD'})],[],ORDER),/currency/);
 assert.throws(()=>readCashfreePayment([payment(),payment()],[],ORDER),/Ambiguous/);
 assert.throws(()=>readCashfreePayment([payment({payment_status:'FAILED'})],[],ORDER),/Ambiguous/);
});

test('refunds beyond the capture are refused rather than stored', () => {
 assert.throws(()=>readCashfreePayment([payment()],[refund({refund_amount:2600.00})],ORDER),/exceeds capture/);
});

test('reconcile captures only on exactly one matching successful payment', () => {
 assert.deepEqual(cashfreeCapture([payment()],ORDER),{gid:'PT-ORD-1',pid:'5567788',amount:250000,eid:'reconcile:5567788'});
 assert.equal(cashfreeCapture([],ORDER),null);
 assert.equal(cashfreeCapture([payment({payment_status:'FAILED'})],ORDER),null);
 assert.equal(cashfreeCapture([payment({payment_amount:2400})],ORDER),null);
 assert.equal(cashfreeCapture([payment({order_id:'PT-ORD-9'})],ORDER),null);
 assert.equal(cashfreeCapture([payment(),payment()],ORDER),null);
 assert.equal(cashfreeCapture(undefined,ORDER),null);
});

test('reconcile refuses a payment identifier that is not a provider id', () => {
 assert.equal(cashfreeCapture([payment({cf_payment_id:'drop table orders'})],ORDER),null);
 assert.equal(cashfreeCapture([payment({cf_payment_id:null})],ORDER),null);
});

test('partial refund checks full capture, reserves pending amounts and resumes a prior job',async()=>{
 const {planRefund}=await import('../src/lib/cashfree-reconciliation-core.ts');
 const job={...JOB,amount_paise:50000};
 const pending=refund({refund_id:'other',refund_amount:2000,refund_status:'PENDING_APPROVAL'});
 assert.equal(planRefund([payment()],[pending],ORDER,job),null);
 assert.throws(()=>planRefund([payment()],[pending],ORDER,JOB),/remaining/);
 const previous=refund({refund_amount:500});
 assert.equal(planRefund([payment()],[previous],ORDER,job),previous);
 assert.throws(()=>planRefund([payment()],{},ORDER,job),/missing/);
 assert.equal(readCashfreeRefund(refund({refund_status:'REJECTED'}),JOB).status,'failed');
 assert.equal(readCashfreeRefund(refund({refund_status:'PENDING_APPROVAL'}),JOB).status,'pending');
});
test('reconciliation refuses wrong identities, unknown statuses and duplicate events',()=>{
 for(const row of [null,refund({order_id:'elsewhere'}),refund({cf_payment_id:'elsewhere'}),refund({refund_status:'NEW_STATUS'})]){
  assert.throws(()=>readCashfreePayment([payment()],[row],ORDER));
 }
 const partial=refund({refund_amount:200});
 assert.throws(()=>readCashfreePayment([payment()],[partial,partial],ORDER),/duplicate/);
 assert.equal(cashfreeCapture([payment(),payment({payment_amount:100})],ORDER),null);
});
