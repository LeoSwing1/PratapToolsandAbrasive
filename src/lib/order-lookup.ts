import 'server-only';
import {db,databaseConfigured} from './db';
import {normaliseMobile,normaliseReference} from './order-lookup-core';
import {trackingLookupKey} from './track-token';
export type LookupResult={ok:true;orderId:string}|{ok:false;reason:string};
export async function lookupOrder(referenceRaw:string,mobileRaw:string):Promise<LookupResult>{
 const fail={ok:false as const,reason:'Unable to verify that order. Check both fields or try again later.'};
 const ref=normaliseReference(referenceRaw).toLowerCase(), mobile=normaliseMobile(mobileRaw);
 if(process.env.PT_PRIVATE_PREVIEW==='true'||process.env.VERCEL_ENV==='preview'||!databaseConfigured()||!mobile||!/^([0-9a-f]{8}|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|[0-9]{8,30})$/.test(ref))return fail;
 try{const r=await db().rpc('lookup_guest_tracking',{ref,mobile_number:mobile,ref_key:trackingLookupKey('reference',ref),mobile_key:trackingLookupKey('mobile',mobile)});return !r.error&&typeof r.data==='string'?{ok:true,orderId:r.data}:fail;}catch{return fail;}
}
