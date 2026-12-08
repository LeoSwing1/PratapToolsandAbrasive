import 'server-only';
import {db} from './db';
import {shipping} from './shiprocket';
import {chooseCourier} from './fulfillment-core';
import {checked} from './operations';import {packageComposition} from './package-core';
export async function verifyCheckoutDelivery(items:{id:string;quantity:number}[],pincode:string,method:'cod'|'prepaid',total:number){
 // Configured customer charges are unchanged. Provider rates are logistics costs, not customer prices.
 if(process.env.CHECKOUT_REQUIRE_LIVE_SERVICEABILITY!=='true')return null;
 if(!items.length)throw Error('Empty cart');
 const pickup=process.env.SHIPROCKET_PICKUP_PINCODE;
 if(!pickup||!/^[1-9]\d{5}$/.test(pickup))throw Error('Delivery configuration unavailable');
 const item=items[0];
 const rule=items.length>1?(await checked(db().rpc('find_mixed_package',{comp:packageComposition(items)})))?.[0]:await checked(db().from('fulfillment_rules').select('*').eq('product_id',item.id).eq('quantity',item.quantity).eq('enabled',true).maybeSingle());
 if(!rule)throw Error('This package needs delivery confirmation');
 const ship=await shipping();
 const quote=await ship('courier/serviceability/?'+new URLSearchParams({pickup_postcode:pickup,delivery_postcode:pincode,cod:method==='cod'?'1':'0',weight:String(rule.weight),length:String(Math.ceil(Number(rule.length))),breadth:String(Math.ceil(Number(rule.breadth))),height:String(Math.ceil(Number(rule.height))),declared_value:String(Math.ceil(total/100))}));
 if(!chooseCourier(quote,rule.allowed_couriers,rule.max_rate_paise,method==='cod'))throw Error('No approved courier is available for this delivery');
 return {verified:true};
}
