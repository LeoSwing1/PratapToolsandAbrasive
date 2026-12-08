import {admin,db} from '../../../../lib/db';
import {sameOrigin} from '../../../../lib/commerce';
import {providerHealth} from '../../../../lib/provider-health';
export const dynamic='force-dynamic';
export const maxDuration=30;
const headers={'Cache-Control':'private, no-store'};
export async function POST(req:Request){
 if(!sameOrigin(req)||!await admin())return Response.json({error:'Unauthorized'},{status:403,headers});
 try{const [read,providers]=await Promise.all([db().from('products').select('id').limit(1),providerHealth()]);return Response.json({checkedAt:new Date().toISOString(),rows:[{service:'Supabase',status:read.error?'Check failed':'API responding',detail:read.error?'Catalogue query failed. Check migrations and server configuration.':'Authorized catalogue query succeeded.'},...providers]},{headers});}catch{return Response.json({error:'Connection check failed'},{status:503,headers});}
}
