import {readFileSync} from 'node:fs';
import {config,request} from './supabase-admin.mjs';
import {ask} from './terminal-input.mjs';
import {merchantInput} from '../src/lib/merchant-core.ts';
try{
 const c=config(),data=merchantInput(JSON.parse(readFileSync('private-merchant/gst-profile.json','utf8')));
 // Do not overwrite a separately entered PAN-specific name or an existing profile.
 const existing=await request(c,'/rest/v1/merchant_profile?select=id&limit=1');
 if(existing.length)throw Error('Profile already exists. Use the owner workspace to review it instead.');
 const email=(process.env.PT_ADMIN_EMAIL||await ask('Authorized administrator email:')).trim().toLowerCase();
 const password=await ask('Administrator password:',{secret:true});
 const token=await request(c,'/auth/v1/token?grant_type=password',{method:'POST',publicAccess:true,body:{email,password}});
 const who=token?.user?.id;if(!who)throw Error('Administrator authentication failed');
 const admins=await request(c,'/rest/v1/admins?select=user_id&user_id=eq.'+encodeURIComponent(who));if(admins.length!==1)throw Error('Owner access required');
 console.log('GST certificate draft: '+data.legal+' | '+data.trade+' | state '+data.region+'.');
 console.log('Review private-merchant/gst-profile.json before continuing. No bank details or PAN document is stored.');
 if(await ask('Stage profile and matching unapproved billing identity (type STAGE):')!=='STAGE')throw Error('Cancelled');
 await request(c,'/rest/v1/rpc/save_merchant_profile',{method:'POST',body:{who,...data,stage_billing:true}});
 console.log('Merchant profile saved; existing matching approved billing remains unchanged. Provider KYC and fee tax approvals are separate.');
}catch(e){console.error('Merchant staging stopped:',e.message);process.exitCode=1;}
