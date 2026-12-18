import test from 'node:test';import assert from 'node:assert/strict';import {readFileSync} from 'node:fs';import {classifyResult,executeStep,summarizeSteps,rotateTasks} from '../src/lib/automation-core.ts';import {dailyReportText} from '../src/lib/owner-digest-core.ts';
const read=p=>readFileSync(p,'utf8');
test('worker does not count disabled, idle or undefined results as completed',()=>{for(const v of [undefined,null,0,false,{status:'idle'},{status:'disabled'},{status:'busy'}])assert.ok(!['done','accepted'].includes(classifyResult(v)));assert.equal(classifyResult({status:'captured'}),'done');assert.equal(classifyResult({status:'review required'}),'review');assert.equal(classifyResult({status:'retry'}),'retry');});
test('rotating worker lanes give every task a first turn even under sustained load',()=>{const tasks=Array.from({length:18},(_,i)=>i);const first=new Set();for(let i=0;i<18;i++){const q=rotateTasks(tasks,i);first.add(q[0]);assert.equal(new Set(q).size,18);}assert.equal(first.size,18);assert.deepEqual(rotateTasks(tasks,18),tasks);assert.throws(()=>rotateTasks(tasks,-1));});
test('worker records real exceptions, provider pending states and time-budget deferral',async()=>{let called=0;const clock=()=>10;const steps=[await executeStep('sent',async()=>({status:'accepted'}),100,clock),await executeStep('empty',async()=>({status:'idle'}),100,clock),await executeStep('pending',async()=>({status:'pending'}),100,clock),await executeStep('fail',async()=>{throw Error('private detail')},100,clock),await executeStep('defer',async()=>{called++},10,clock)];assert.equal(called,0);const result=summarizeSteps(steps);assert.deepEqual([result.completed,result.exceptions,result.skipped,result.idle,result.pending],[1,1,1,1,1]);assert.doesNotMatch(JSON.stringify(result),/private detail/);});
const snapshot={sales_day:'2026-12-07',confirmed_orders:2,confirmed_value_paise:125050,pending_payments:1,awaiting_packing:2,low_stock:1,low_stock_items:[{sku:'STG',name:'Synthetic test',stock:2}],job_reviews:3,payment_reviews:1,refund_reviews:0,reverse_reviews:1,print_reviews:0,notification_reviews:1};
test('the daily report separates money received from money merely owed',()=>{
 /* Rewritten for the 8 PM same-day summary (migration 066). The old snapshot reported yesterday
    after 09:00 and had no money section at all; the rule under test is the same one, and it now
    has more to catch: an uncollected COD order must never appear as cash. The full set of
    assertions lives in tests/daily-business-summary.test.mjs. */
 const snap={sales_day:'2026-12-18',orders_received:2,confirmed_orders:2,cancelled_orders:0,
  total_sales_paise:125050,prepaid_orders:1,prepaid_value_paise:100000,cod_orders:1,
  cod_value_paise:25050,discount_paise:0,gst_collected_paise:19050,
  online_received_paise:100000,cod_pending_paise:25050,cod_collected_paise:0,refunded_paise:0,
  gateway_fee_paise:0,awaiting_packing:1,packed_today:0,dispatched_today:0,delivered_today:0,
  shipment_exceptions:0,needs_attention:0,active_products:1,units_sold:2,low_stock:1,
  out_of_stock:0,low_stock_items:[{sku:'STG',name:'Synthetic test',stock:2}]};
 const text=dailyReportText(snap);
 assert.match(text,/Online payments received: INR 1,000\.00/);
 assert.match(text,/COD awaiting collection: INR 250\.50\s+NOT received/);
 assert.match(text,/STG — Synthetic test: 2/);
 for(const bad of [{...snap,online_received_paise:-1},{...snap,low_stock:NaN},{...snap,cancelled_orders:3}])
  assert.throws(()=>dailyReportText(bad));
});

test('shipping provider evidence and label queue are committed by one claimed RPC',()=>{const sql=read('supabase/migrations/028_automation_reliability.sql'),ops=read('src/lib/operations.ts');assert.match(sql,/status='running' for update/);assert.match(sql,/insert into print_jobs\(order_id,kind\) values\(oid,'label'\)/);assert.equal((ops.match(/rpc\('finish_shipping_stage'/g)||[]).length,3);assert.match(ops,/\.eq\('kind',kind\)\.eq\('status','running'\)/);});
test('local evidence repair never automatically releases recovered physical print jobs',()=>{const sql=read('supabase/migrations/028_automation_reliability.sql');assert.match(sql,/'label',false,'Recovered legacy label/);assert.match(sql,/'invoice',false,'Recovered legacy invoice/);assert.match(sql,/next_dispatch_job/);assert.match(sql,/s\.delivery_status not in/);assert.match(sql,/grant execute on function public.finish_shipping_stage/);});
test('daily report is opt-in, unique per IST day, bounded and does not backfill previous reports',()=>{const sql=read('supabase/migrations/028_automation_reliability.sql'),sender=read('src/lib/owner-digest.ts');assert.match(sql,/report_day date primary key/);assert.match(sql,/time '09:00'/);assert.match(sql,/report_day<day or attempts>=3/);assert.match(sql,/Asia\/Kolkata/);assert.match(sender,/OWNER_DAILY_REPORT_ENABLED!=='true'/);assert.match(sender,/job.recipient!==to/);assert.match(sender,/r.status===429&&job.attempts<3/);});
test('invoice email stores provider acceptance ID and retries only explicit rate limit',()=>{const s=read('src/lib/customer-invoice.ts');assert.match(s,/response.status===429/);assert.match(s,/provider_id:result.id/);assert.match(s,/status:'review'/);});
