import 'server-only';
import {db} from './db';import {readTracking} from './reconciliation-core';import {shipping} from './shiprocket';import {razor} from './razorpay';
export async function checked<T>(q:PromiseLike<{data:T,error:unknown}>):Promise<T>{const r=await q;if(r.error)throw Error('Database operation failed');return r.data;}
export async function operation(id:string,action:string,input:{weight?:number,length?:number,breadth?:number,height?:number,courier?:number,destination?:string}={}){
 const d=db();const o=await checked(d.from('orders').select('*').eq('id',id).single());if(!o)throw Error('Order unavailable');
 if(action==='reconcile'){
  if(o.payment_method!=='prepaid'||o.payment_status==='paid')return {status:'not required'};
  if(o.gateway_order_id){const p=await razor('orders/'+o.gateway_order_id+'/payments');const captures=(p.items??[]).filter((x:any)=>x.status==='captured'&&x.currency==='INR'&&x.order_id===o.gateway_order_id&&x.amount===o.total_paise);if(captures.length===1){await checked(d.rpc('capture_order',{gid:o.gateway_order_id,pid:captures[0].id,amount:captures[0].amount,eid:'reconcile:'+captures[0].id}));await checked(d.from('payment_reviews').delete().eq('order_id',id));return {status:'captured'};}}
  await checked(d.from('payment_reviews').upsert({order_id:id,reason:'No verified single capture; retain stock until provider payment finality is confirmed',updated_at:new Date().toISOString()}));return {status:'review required'};
 }
 if(o.status!=='confirmed'||(o.payment_method==='prepaid'&&o.payment_status!=='paid'))throw Error('Order not confirmed');
 if(action==='invoice')return {number:await checked(d.rpc('issue_invoice',{oid:id,destination_code:input.destination}))};
 if(action==='package'){await checked(d.rpc('save_order_package',{oid:id,w:input.weight,l:input.length,b:input.breadth,h:input.height}));return {status:'saved'};}
 const ship=await shipping();const s=await checked(d.from('shipments').select('*').eq('order_id',id).maybeSingle());
 if(action==='tracking'){if(!s?.awb)throw Error('AWB not assigned');await checked(d.from('shipments').update({tracking_checked_at:new Date().toISOString()}).eq('order_id',id));const t=await ship('courier/track/awb/'+encodeURIComponent(s.awb));const v=readTracking(t,s.awb);await checked(d.rpc('save_tracking',{oid:id,expected_awb:s.awb,st:v.status,code:v.code,description:v.description,raw:t}));return v;}
 const pack=await checked(d.from('shipment_packages').select('*').eq('order_id',id).single());if(!pack)throw Error('Package missing');
 if(action==='serviceability'){const pickup=process.env.SHIPROCKET_PICKUP_PINCODE;if(!pickup||!/^\d{6}$/.test(pickup))throw Error('Pickup pincode missing');return ship('courier/serviceability/?'+new URLSearchParams({pickup_postcode:pickup,delivery_postcode:o.pincode,weight:String(pack.weight),length:String(Math.ceil(Number(pack.length))),breadth:String(Math.ceil(Number(pack.breadth))),height:String(Math.ceil(Number(pack.height))),declared_value:String(Math.ceil(Number(o.total_paise)/100)),cod:o.payment_method==='cod'?'1':'0'}));}
 const kind=action==='create'?'shipment':action==='awb'?'awb':action==='label'?'label':'';if(!kind)throw Error('Unknown action');
 if(action!=='create')await checked(d.from('jobs').upsert({order_id:id,kind,status:'blocked'},{onConflict:'order_id,kind',ignoreDuplicates:true}));
 if(!await checked(d.rpc('claim_operation',{oid:id,k:kind})))throw Error('Operation already running or requires review');
 try{
 if(action==='create'){
  if(s?.shipment_id)throw Error('Shipment already exists');if(!process.env.SHIPROCKET_PICKUP_LOCATION)throw Error('Pickup location missing');
  const lockedPack=await checked(d.from('shipment_packages').select('*').eq('order_id',id).single());if(!lockedPack)throw Error('Package missing');const items=await checked(d.from('order_items').select('*').eq('order_id',id));if(!items?.length)throw Error('No items');
  const r=await ship('orders/create/adhoc',{order_id:id,order_date:new Date(o.created_at).toLocaleString('sv-SE',{timeZone:'Asia/Kolkata'}).slice(0,16),pickup_location:process.env.SHIPROCKET_PICKUP_LOCATION,billing_customer_name:o.customer_name,billing_last_name:'',billing_address:o.address,billing_city:o.city,billing_state:o.state,billing_pincode:o.pincode,billing_country:'India',billing_email:o.email,billing_phone:o.mobile,shipping_is_billing:true,order_items:items.map(i=>({name:i.name,sku:i.sku,units:i.quantity,selling_price:i.unit_paise/100})),payment_method:o.payment_method==='cod'?'COD':'Prepaid',sub_total:o.subtotal_paise/100,shipping_charges:o.shipping_paise/100,transaction_charges:o.cod_paise/100,length:lockedPack.length,breadth:lockedPack.breadth,height:lockedPack.height,weight:lockedPack.weight});
  if(!Number.isSafeInteger(r.order_id)||r.order_id<=0||!Number.isSafeInteger(r.shipment_id)||r.shipment_id<=0)throw Error('Provider identifiers missing');await checked(d.rpc('finish_shipping_stage',{oid:id,k:kind,provider_order:r.order_id,provider_shipment:r.shipment_id}));
 }else if(action==='awb'){
  if(!s?.shipment_id||s.awb||!input.courier)throw Error('Shipment or courier unavailable');const r=await ship('courier/assign/awb',{shipment_id:s.shipment_id,courier_id:input.courier});const a=r.response?.data;if(r.awb_assign_status!==1||!a?.awb_code)throw Error('AWB not confirmed');await checked(d.rpc('finish_shipping_stage',{oid:id,k:kind,provider_awb:String(a.awb_code),provider_courier:a.courier_name??null}));
 }else{
  if(!s?.shipment_id||!s.awb)throw Error('AWB required');const r=await ship('courier/generate/label',{shipment_id:[s.shipment_id]});if(r.label_created!==1||typeof r.label_url!=='string'||!r.label_url.startsWith('https://'))throw Error('Label not confirmed');const label=new URL(r.label_url);if(label.protocol!=='https:'||label.username||label.password)throw Error('Invalid label URL');await checked(d.rpc('finish_shipping_stage',{oid:id,k:kind,provider_label:label.href}));
 }
 return {status:'done'};
 }catch(e){await checked(d.from('jobs').update({status:'review',error:'Provider operation uncertain; inspect provider before retry',updated_at:new Date().toISOString()}).eq('order_id',id).eq('kind',kind).eq('status','running'));throw e;}
}
