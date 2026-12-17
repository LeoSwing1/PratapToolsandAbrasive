import {createHmac,timingSafeEqual} from 'node:crypto';

/* Guest order tracking.
   A customer who proves they hold the order (order reference + the mobile number recorded on
   that order) is issued a short-lived signed token for that one order id. The token is stored in
   an httpOnly cookie and is the ONLY thing it grants: read access to that single order's tracking
   view. It is not a session, it carries no customer identity, and it cannot be used to list other
   orders or to reach the account portal. */

const TTL_MS=60*60*1000;
const MAX=5;
export const TRACK_COOKIE='pt_track';

function key(){
 const secret=process.env.PT_TRACK_SECRET;
 if(!secret||secret.length<32)throw Error('Tracking secret unavailable');
 return secret;
}

export function signTrack(orderId:string,now=Date.now()):string{
 const expiry=now+TTL_MS;
 const body=`${orderId}.${expiry}`;
 return `${body}.${createHmac('sha256',key()).update('tracking:v1:'+body).digest('base64url')}`;
}

export function verifyTrack(token:string,now=Date.now()):string|null{
 const parts=token.split('.');
 if(parts.length!==3)return null;
 const [orderId,expiry,mac]=parts;
 if(!/^[0-9a-f-]{36}$/i.test(orderId)||!/^\d{10,16}$/.test(expiry)||Number(expiry)<=now||Number(expiry)>now+TTL_MS)return null;
 if(!process.env.PT_TRACK_SECRET||process.env.PT_TRACK_SECRET.length<32)return null;
 const expected=createHmac('sha256',key()).update(`tracking:v1:${orderId}.${expiry}`).digest('base64url');
 const a=Buffer.from(mac),b=Buffer.from(expected);
 if(a.length!==b.length||!timingSafeEqual(a,b))return null;
 return orderId;
}

/* Parses a cookie value into the order ids it still proves. Invalid or expired entries are dropped
   rather than failing the whole cookie, so one stale token never blocks a valid one. */
export function trackedIds(cookieValue:string|undefined,now=Date.now()):string[]{
 if(!cookieValue)return [];
 const ids:string[]=[];
 for(const token of cookieValue.split('~').slice(0,MAX)){
  const id=verifyTrack(token,now);
  if(id&&!ids.includes(id))ids.push(id);
 }
 return ids;
}

/* Adds a new token to the front of the cookie value, keeping at most MAX recent orders. */
export function withTrack(cookieValue:string|undefined,orderId:string,now=Date.now()):string{
 const kept=(cookieValue??'').split('~').filter(t=>{const id=verifyTrack(t,now);return id&&id!==orderId});
 return [signTrack(orderId,now),...kept].slice(0,MAX).join('~');
}

export function trackingLookupKey(kind:string,value:string){return createHmac("sha256",key()).update("lookup:v1:"+kind+":"+value).digest("hex");}
