import 'server-only';import {db} from './db';import {checked} from './operations';import {shipping} from './shiprocket';import {chooseCourier} from './fulfillment-core';import {packageComposition} from './package-core';
export async function autoFulfillNext(){
 const d=db();const oid=await checked(d.rpc('next_fulfillment_candidate'));if(!oid)return {status:'idle'};
 const record=async(status:string,detail:string)=>checked(d.from('fulfillment_checks').upsert({order_id:oid,status,detail,checked_at:new Date().toISOString()}));
 try{const [o,items]=await Promise.all([checked(d.from('orders').select('pincode,payment_method,total_paise').eq('id',oid).single()),checked(d.from('order_items').select('product_id,quantity').eq('order_id',oid))]);
 if(!o||!items)throw Error('Order or item data unavailable');
 const mixed=items.length>1;const rule=mixed?(await checked(d.rpc('find_mixed_package',{comp:packageComposition(items.map(i=>({id:i.product_id,quantity:i.quantity})))})))?.[0]:items.length===1?await checked(d.from('fulfillment_rules').select('*').eq('product_id',items[0].product_id).eq('quantity',items[0].quantity).eq('enabled',true).maybeSingle()):null;if(!rule){await record('manual','No approved exact-composition measured package');return {status:'review'};}
 const pickup=process.env.SHIPROCKET_PICKUP_PINCODE;if(!pickup||!/^\d{6}$/.test(pickup))throw Error('Pickup configuration missing');
 const ship=await shipping();const q=await ship('courier/serviceability/?'+new URLSearchParams({pickup_postcode:pickup,delivery_postcode:o.pincode,cod:o.payment_method==='cod'?'1':'0',weight:String(rule.weight),length:String(Math.ceil(Number(rule.length))),breadth:String(Math.ceil(Number(rule.breadth))),height:String(Math.ceil(Number(rule.height))),declared_value:String(Math.ceil(Number(o.total_paise)/100))}));
 const pick=chooseCourier(q,rule.allowed_couriers,rule.max_rate_paise,o.payment_method==='cod');if(!pick){await record('manual','No allowed courier within approved quote cap');return {status:'review'};}
 const ok=await checked(d.rpc(mixed?'auto_approve_mixed_fulfillment':'auto_approve_fulfillment',{oid,rev:rule.revision,courier:pick.id,rate:pick.rate}));if(!ok){await record('manual','Order or approval changed during serviceability check');return {status:'review'};}return {status:'done'};
 }catch{await record('error','Serviceability unavailable; no shipment created by this check');throw Error('Automatic fulfillment check failed');}
}
