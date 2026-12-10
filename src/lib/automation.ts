import {mailConfigured} from './mail-provider';
import 'server-only';
import {db} from './db';
import {checked,operation} from './operations';
import {sendConfirmation} from './notifications';
import {sendOwnerAlert} from './owner-alerts';
import {syncNextPayment,processRefund} from './finance-returns';
import {dispatchNext} from './dispatch';
import {sendTrackingMail} from './tracking-mail';
import {sendCustomerInvoice} from './customer-invoice';
import {processReverseShipment,trackReverseShipment} from './reverse-shipping';
import {processCartReminder,processOwnerWhatsApp,processCustomerWhatsApp} from './communication-worker';
import {autoFulfillNext} from './fulfillment';
import {executeStep,summarizeSteps,rotateTasks,type StepRecord} from './automation-core';
import {sendPrintHealth} from './print-health';
import {sendInventoryHourly} from './inventory-hourly';
import {sendOwnerDailyReport} from './owner-digest';
import {automationPrerequisites} from './automation-readiness';
export async function runAutomation(){
 if(process.env.PT_PRIVATE_PREVIEW==='true'||process.env.VERCEL_ENV==='preview')return {status:'disabled'};
 const d=db(), rid=await checked(d.rpc('automation_start'));if(!rid)return {status:'busy'};
 const steps:StepRecord[]=[];
 const deadline=Date.now()+15000;
 async function step(name:string,fn:()=>Promise<unknown>){steps.push(await executeStep(name,fn,deadline));}
 try{
 await checked(d.rpc('automation_recover'));
 await step('repair-local',()=>checked(d.rpc('repair_local_automation')));
 await step('prune-signals',()=>checked(d.rpc('prune_live_signals')));
 
 const cfg=await checked(d.from('automation_settings').select('*').eq('id',true).single());
 const cleanup=await checked(d.from('jobs').select('order_id').eq('kind','cart_cleanup').eq('status','ready').order('created_at').limit(5));for(const j of cleanup??[])if(j.order_id)await step('cart-cleanup',()=>checked(d.rpc('clean_paid_cart',{oid:j.order_id}))); 
 const lane=await checked(d.rpc('advance_operations_lane'));
 if(!cfg)throw Error('Automation settings unavailable');
 const disabled={status:'disabled'},idle={status:'idle'};
 const prerequisites=automationPrerequisites(process.env);
 const configuredShipping=process.env.SHIPROCKET_ENABLED==='true'&&prerequisites.ship.length===0;
 const configuredPayment=prerequisites.razor.length===0;
 const emailEnabled=process.env.NOTIFICATIONS_ENABLED==='true'&&mailConfigured();
 const tasks:{name:string;fn:()=>Promise<unknown>}[]=[
 {name:'payment-recovery',fn:async()=>{if(!configuredPayment)return disabled;const expired=await checked(d.from('orders').select('id').eq('status','pending').eq('payment_method','prepaid').lt('expires_at',new Date().toISOString()).lt('recovery_checked_at',new Date(Date.now()-300000).toISOString()).order('recovery_checked_at').order('expires_at').limit(1));const o=expired?.[0];if(!o)return idle;await checked(d.from('orders').update({recovery_checked_at:new Date().toISOString()}).eq('id',o.id));return operation(o.id,'reconcile');}},
 {name:'billing',fn:async()=>cfg.enabled&&cfg.auto_invoice?checked(d.rpc('auto_bill_next')):disabled},
 {name:'customer-email',fn:async()=>{if(!emailEnabled)return disabled;const rows=await checked(d.from('jobs').select('order_id').eq('kind','notification').in('status',['ready','retry']).lte('next_attempt_at',new Date().toISOString()).lt('attempts',3).order('next_attempt_at').order('created_at').limit(1));const j=rows?.[0];if(!j?.order_id)return idle;await sendConfirmation(j.order_id);const job=await checked(d.from('jobs').select('status').eq('order_id',j.order_id).eq('kind','notification').single());if(!job)throw Error('Notification job unavailable');return {status:job.status};}},
 {name:'owner-email',fn:()=>sendOwnerAlert()},
 {name:'approved-fulfillment',fn:async()=>{
 if(!cfg.enabled)return disabled;
 const approvals=await checked(d.rpc('pending_fulfillment_approvals'));
 for(const a of approvals??[]){if(Date.now()>=deadline)return {status:'deferred'};
 await checked(d.from('fulfillment_approvals').update({last_considered_at:new Date().toISOString()}).eq('order_id',a.order_id));
 const [order,jobs,s]=await Promise.all([checked(d.from('orders').select('status,payment_method,payment_status').eq('id',a.order_id).single()),checked(d.from('jobs').select('kind,status,next_attempt_at').eq('order_id',a.order_id)),checked(d.from('shipments').select('*').eq('order_id',a.order_id).maybeSingle())]);
 if(!order||order.status!=='confirmed'||(order.payment_method==='prepaid'&&order.payment_status!=='paid'))continue;
 const eligible=(k:string)=>jobs?.some(j=>j.kind===k&&['ready','blocked','retry'].includes(j.status)&&new Date(j.next_attempt_at).getTime()<=Date.now());
 if(cfg.auto_invoice&&a.destination_code&&eligible('invoice')){if(!await checked(d.rpc('claim_operation',{oid:a.order_id,k:'invoice'})))continue;try{await operation(a.order_id,'invoice',{destination:a.destination_code});return {status:'done'};}catch(e){await checked(d.from('jobs').update({status:'review',error:'Invoice prerequisites require review',updated_at:new Date().toISOString()}).eq('order_id',a.order_id).eq('kind','invoice').eq('status','running'));throw e;}}
 if(!configuredShipping)continue;
 if(cfg.auto_shipment&&a.courier_id&&!s?.shipment_id&&eligible('shipment'))return operation(a.order_id,'create');
 if(cfg.auto_shipment&&a.courier_id&&s?.shipment_id&&!s.awb&&(!jobs?.some(j=>j.kind==='awb')||eligible('awb')))return operation(a.order_id,'awb',{courier:a.courier_id});
 if(cfg.auto_label&&s?.awb&&!s.label_url&&(!jobs?.some(j=>j.kind==='label')||eligible('label')))return operation(a.order_id,'label');
 }return idle;}},
 {name:'dispatch',fn:async()=>cfg.enabled&&configuredShipping?dispatchNext():disabled},
 {name:'courier-selection',fn:async()=>cfg.enabled&&cfg.auto_shipment&&configuredShipping?autoFulfillNext():disabled},
 {name:'shipment-tracking',fn:async()=>{if(!cfg.enabled||!cfg.auto_tracking||!configuredShipping)return disabled;const rows=await checked(d.from('shipments').select('order_id').not('awb','is',null).not('delivery_status','in','(delivered,rto_delivered,cancelled,lost,destroyed)').lt('tracking_checked_at',new Date(Date.now()-3600000).toISOString()).order('tracking_checked_at').limit(1));const row=rows?.[0];if(!row)return idle;await operation(row.order_id,'tracking');return {status:'done'};}},
 {name:'tracking-email',fn:()=>sendTrackingMail()},
 {name:'customer-invoice-email',fn:async()=>{if(!emailEnabled||process.env.CUSTOMER_INVOICE_EMAILS!=='true')return disabled;const rows=await checked(d.from('jobs').select('order_id').eq('kind','invoice_email').in('status',['ready','retry']).lte('next_attempt_at',new Date().toISOString()).lt('attempts',3).order('next_attempt_at').order('created_at').limit(1));return rows?.[0]?.order_id?sendCustomerInvoice(rows[0].order_id):idle;}},
 {name:'refund',fn:()=>configuredPayment?processRefund():Promise.resolve(disabled)},
 {name:'reverse-booking',fn:()=>configuredShipping?processReverseShipment():Promise.resolve(disabled)},
 {name:'reverse-tracking',fn:()=>configuredShipping?trackReverseShipment():Promise.resolve(disabled)},
 {name:'payment-ledger',fn:()=>configuredPayment?syncNextPayment():Promise.resolve(disabled)},
 {name:'bank-match',fn:()=>checked(d.rpc('match_bank_lines'))},
 {name:'cart-reminder',fn:()=>processCartReminder()},
 {name:'owner-whatsapp',fn:()=>processOwnerWhatsApp()},
 {name:'owner-daily-report',fn:()=>sendOwnerDailyReport()},
 {name:'customer-whatsapp',fn:()=>processCustomerWhatsApp()},
 {name:'settlement-allocation',fn:()=>checked(d.rpc('match_settlement_batches'))},
 {name:'inventory-hourly',fn:()=>sendInventoryHourly()},
 {name:'print-health',fn:()=>sendPrintHealth()},
 {name:'credit-note-drafts',fn:()=>checked(d.rpc('prepare_credit_notes'))},
 ];
 for(const task of rotateTasks(tasks,lane))await step(task.name,task.fn);
 const summary=summarizeSteps(steps);
 await checked(d.from('automation_runs').update({status:summary.exceptions?'attention':'done',finished_at:new Date().toISOString(),summary}).eq('id',rid));return summary;
 }catch{await d.from('automation_runs').update({status:'failed',finished_at:new Date().toISOString(),summary:summarizeSteps(steps)}).eq('id',rid);throw Error('Automation failed');}
}
