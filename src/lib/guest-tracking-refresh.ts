import 'server-only';
import {db} from './db';import {operation} from './operations';
// Shared database cooldown across concurrent requests and server instances.
export async function refreshGuestTracking(id:string){if(process.env.PT_PRIVATE_PREVIEW==='true'||process.env.VERCEL_ENV==='preview')return false;const r=await db().rpc('claim_guest_tracking_refresh',{oid:id});if(r.error||r.data!==true)return false;await operation(id,'tracking');return true;}
