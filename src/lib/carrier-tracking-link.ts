export const SHIPROCKET_TRACKING_HOME='https://track.shiprocket.co/';
// The URL is usable only from a carrier response containing the same AWB as the authorized order.
export function carrierTrackingLink(raw:unknown,awb:string|null|undefined):string|null{
 if(!awb||!raw||typeof raw!=='object')return null;
 const data=(raw as {tracking_data?:{shipment_track?:unknown;track_url?:unknown}}).tracking_data;
 if(!data||!Array.isArray(data.shipment_track)||!data.shipment_track.some(row=>row&&String(row.awb_code??'')===awb)||typeof data.track_url!=='string')return null;
 try{const u=new URL(data.track_url);const host=u.hostname.toLowerCase();if(u.protocol!=='https:'||u.username||u.password||u.port||!(host==='track.shiprocket.co'||host==='track.shiprocket.in'||host==='shiprocket.co'||host==='www.shiprocket.in'||host==='shiprocket.in'))return null;return u.href;}catch{return null;}
}
