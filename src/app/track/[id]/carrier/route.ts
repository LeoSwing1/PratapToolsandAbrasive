import {accessibleOrder} from '../../../../lib/order-access';
import {db} from '../../../../lib/db';
import {carrierTrackingLink,SHIPROCKET_TRACKING_HOME} from '../../../../lib/carrier-tracking-link';
export const dynamic='force-dynamic';
export async function GET(_req:Request,{params}:{params:Promise<{id:string}>}){const {id}=await params;try{const o=await accessibleOrder(id,true);if(!o)return new Response('Order not available',{status:404});const r=await db().from('shipments').select('awb,tracking').eq('order_id',id).maybeSingle();if(r.error)return new Response('Tracking temporarily unavailable',{status:503});if(!r.data?.awb)return new Response('AWB not assigned yet',{status:409});return new Response(null,{status:303,headers:{Location:carrierTrackingLink(r.data.tracking,r.data.awb)??SHIPROCKET_TRACKING_HOME,'Cache-Control':'private, no-store','Referrer-Policy':'no-referrer'}});}catch{return new Response('Tracking temporarily unavailable',{status:503});}}
