import 'server-only';
import {db} from './db';
export async function auditSignIn(userId:string,portal:'owner'|'staff'|'customer',accepted:boolean){try{await db().from('auth_security_events').insert({user_id:userId,event:portal+'_sign_in',status:accepted?'success':'role_denied'});}catch{/* Audit unavailability must not turn an authorized login into a failed login. */}}
