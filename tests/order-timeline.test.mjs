import test from 'node:test';
import assert from 'node:assert/strict';
import {orderTimeline,exceptionEvent} from '../src/lib/order-timeline.ts';

const state=(steps,key)=>steps.find(s=>s.key===key)?.state;
const at=(steps,key)=>steps.find(s=>s.key===key)?.at;

test('a new unpaid order has only the first step, and nothing after it is dated',()=>{
 const steps=orderTimeline({order:{status:'pending',created_at:'2026-12-01T10:00:00Z',
  payment_method:'prepaid',payment_status:'pending'}});
 assert.equal(state(steps,'confirmed'),'current');
 assert.equal(at(steps,'confirmed'),'2026-12-01T10:00:00Z');
 for(const key of ['processing','packed','dispatched','in_transit','out_for_delivery','delivered'])
  assert.equal(state(steps,key),'pending',key);
 assert.ok(steps.every(s=>s.state!=='pending'||!s.at),'a pending step must carry no timestamp');
});

test('payment and invoicing advance the order without touching delivery steps',()=>{
 const steps=orderTimeline({
  order:{status:'confirmed',created_at:'2026-12-01T10:00:00Z',payment_method:'prepaid',payment_status:'paid'},
  invoice:{number:'PT/26-27/0042',issued_at:'2026-12-01T10:05:00Z'}});
 assert.equal(state(steps,'confirmed'),'done');
 assert.equal(state(steps,'processing'),'current');
 assert.equal(at(steps,'processing'),'2026-12-01T10:05:00Z');
 assert.match(steps.find(s=>s.key==='processing').detail,/PT\/26-27\/0042/);
 assert.equal(state(steps,'packed'),'pending');
});

test('a confirmed cash-on-delivery order counts as processing without a payment record',()=>{
 const steps=orderTimeline({order:{status:'confirmed',created_at:'2026-12-01T10:00:00Z',
  payment_method:'cod',payment_status:'pending'}});
 assert.equal(state(steps,'processing'),'current');
});

test('courier scans drive transit, and the AWB is shown against dispatch',()=>{
 const steps=orderTimeline({
  order:{status:'confirmed',created_at:'2026-12-01T10:00:00Z',payment_method:'cod'},
  shipment:{awb:'1234567890123',courier:'Delhivery',packed_at:'2026-12-02T06:00:00Z',
            dispatched_at:'2026-12-02T09:00:00Z',delivery_status:'in_transit'},
  events:[
   {status:'OUT FOR DELIVERY',observed_at:'2026-12-04T04:00:00Z'},
   {status:'In Transit',observed_at:'2026-12-03T02:00:00Z',description:'Reached Meerut hub'}
  ]});
 assert.equal(state(steps,'packed'),'done');
 assert.equal(at(steps,'packed'),'2026-12-02T06:00:00Z');
 assert.match(steps.find(s=>s.key==='dispatched').detail,/Delhivery · AWB 1234567890123/);
 assert.equal(at(steps,'in_transit'),'2026-12-03T02:00:00Z','earliest scan of a stage wins');
 assert.equal(state(steps,'out_for_delivery'),'current');
 assert.equal(state(steps,'delivered'),'pending');
});

test('delivery completes the timeline',()=>{
 const steps=orderTimeline({
  order:{status:'confirmed',created_at:'2026-12-01T10:00:00Z',payment_method:'cod'},
  shipment:{awb:'1',delivery_status:'delivered'},
  events:[{status:'Delivered',observed_at:'2026-12-05T08:30:00Z'}]});
 assert.equal(state(steps,'delivered'),'done');
 assert.equal(at(steps,'delivered'),'2026-12-05T08:30:00Z');
 assert.ok(steps.filter(s=>s.key!=='delivered').every(s=>s.state==='done'),
  'earlier stages are implied by delivery even when a courier skipped a scan');
});

test('an unrecognised courier scan never invents a stage',()=>{
 const steps=orderTimeline({
  order:{status:'confirmed',created_at:'2026-12-01T10:00:00Z',payment_method:'cod'},
  shipment:{awb:'1'},
  events:[{status:'DATA_RECEIVED',observed_at:'2026-12-02T01:00:00Z'},
          {status:'SOMETHING_NEW',observed_at:'2026-12-02T02:00:00Z'}]});
 assert.equal(state(steps,'in_transit'),'pending');
 assert.equal(state(steps,'dispatched'),'pending');
});

test('exceptions are surfaced and never shown as progress',()=>{
 for(const s of ['RTO_INITIATED','UNDELIVERED','Delivery Exception','LOST','returned'])
  assert.equal(exceptionEvent(s),true,s);
 for(const s of ['In Transit','Delivered','Out for delivery'])assert.equal(exceptionEvent(s),false,s);
 const steps=orderTimeline({
  order:{status:'confirmed',created_at:'2026-12-01T10:00:00Z',payment_method:'cod'},
  shipment:{awb:'1'},
  events:[{status:'In Transit',observed_at:'2026-12-03T02:00:00Z'},
          {status:'UNDELIVERED',observed_at:'2026-12-04T05:00:00Z',description:'Consignee unavailable'}]});
 const problem=steps.at(-1);
 assert.equal(problem.state,'problem');
 assert.equal(problem.detail,'Consignee unavailable');
 assert.equal(state(steps,'delivered'),'pending');
});

test('a cancelled order stops the timeline instead of showing future steps',()=>{
 const steps=orderTimeline({order:{status:'cancelled',created_at:'2026-12-01T10:00:00Z',
  payment_method:'prepaid',payment_status:'pending'}});
 assert.equal(steps.at(-1).key,'cancelled');
 assert.ok(!steps.some(s=>s.state==='pending'));
});
