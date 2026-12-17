import {z} from 'zod';
import {db} from '../../../../lib/db';
import {sameOrigin} from '../../../../lib/commerce';
import {cashfreeSandbox} from '../../../../lib/cashfree-sandbox';
import {labOwner,getLabRun,updateLab,updateUnverifiedLab,verifyLabRun} from '../../../../lib/cashfree-lab';
export const dynamic='force-dynamic';
const response=(body:unknown,status=200)=>Response.json(body,{status,headers:{'Cache-Control':'private, no-store'}});
const attempt=z.object({id:z.string().uuid()});
const input=z.discriminatedUnion('operation',[
 attempt.extend({operation:z.literal('create'),amount:z.number().int().min(100).max(1000000),phone:z.string().regex(/^\d{10}$/),confirm:z.literal(true)}),
 attempt.extend({operation:z.literal('resume')}),attempt.extend({operation:z.literal('verify')}),attempt.extend({operation:z.literal('refund'),confirm:z.literal(true)}),
 z.object({operation:z.literal('settlement'),settlementId:z.string().regex(/^\d{1,40}$/),cursor:z.string().min(1).max(2048).optional()})]);
export async function POST(req:Request){if(!sameOrigin(req))return response({error:'Forbidden'},403);const owner=await labOwner();if(!owner)return response({error:'Owner authorization and local sandbox configuration required'},403);const parsed=input.safeParse(await req.json().catch(()=>null));if(!parsed.success)return response({error:'Invalid sandbox request'},400);const p=parsed.data;try{const api=cashfreeSandbox();if(p.operation==='settlement')return response(await api.settlement(p.settlementId,p.cursor));
 if(p.operation==='create'){
  // Reserve before any provider call. Never create a second order for the same attempt.
  const created=await db().from('cashfree_sandbox_runs').insert({id:p.id,owner_id:owner,amount_paise:p.amount});
  if(created.error)return response({error:'Attempt already reserved or database unavailable. Use Resume with the same ID.'},409);
  try{const order=await api.create(p.id,p.amount,p.phone);await updateUnverifiedLab(p.id,{status:order.status});return response(order);}catch{await updateUnverifiedLab(p.id,{status:'review'}).catch(()=>{});throw Error('Creation uncertain');}
 }
 const run=await getLabRun(p.id,owner);if(!run)return response({error:'Sandbox attempt not found'},404);
 if(p.operation==='verify')return response(await verifyLabRun(p.id,owner));
 if(p.operation==='resume'){const order=await api.resume(p.id,run.amount_paise);if(run.verified_payment_id&&order.status!=='PAID')throw Error('Previously verified capture missing');if(!run.verified_payment_id&&order.status!=='PAID')await updateUnverifiedLab(p.id,{status:order.status});return response(order);}
 const evidence=await verifyLabRun(p.id,owner);if(evidence.status!=='verified-sandbox')return response({error:'Verify a successful sandbox capture before refunding'},409);
 try{const refund=await api.refund(p.id,run.amount_paise);await updateLab(p.id,{refund_status:refund.status,refund_provider_id:refund.providerId});return response(refund);}catch{await updateLab(p.id,{refund_status:'review'}).catch(()=>{});throw Error('Refund uncertain');}
 }catch{return response({error:'Sandbox operation not confirmed. Inspect or resume the same attempt; never create another to resolve uncertainty.'},503);}}
