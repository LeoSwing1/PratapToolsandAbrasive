import {prepaidAvailable} from '../src/lib/cashfree-lab-core.ts';
import {ask} from './terminal-input.mjs';
import {config,request} from './supabase-admin.mjs';
import {providerHealth} from '../src/lib/provider-health.ts';
try{
 if(process.env.PT_PRIVATE_PREVIEW==='true'||process.env.VERCEL_ENV==='preview')throw Error('Commerce activation disabled in private preview');
 const args=process.argv.slice(2);if(!args.includes('--confirm')||args.some(a=>!['--confirm','--prepaid','--fulfillment'].includes(a)))throw Error('Use only after completed staging acceptance: npm run commerce:activate -- --confirm [--prepaid] [--fulfillment]');
 const c=config(),prepaid=args.includes('--prepaid'),fulfillment=args.includes('--fulfillment');
 if(!process.env.CRON_SECRET||process.env.CRON_SECRET.length<32)throw Error('Configure a valid worker secret');
 const email=(process.env.PT_ADMIN_EMAIL||await ask('Authorized administrator email:')).trim().toLowerCase();let user;for(let page=1;page<=100;page++){const r=await request(c,`/auth/v1/admin/users?page=${page}&per_page=100`);if(!Array.isArray(r?.users))throw Error('Unexpected Auth response');user=r.users.find(u=>u.email?.toLowerCase()===email);if(user||r.users.length<100)break;}if(!user?.email_confirmed_at||!user.id)throw Error('Verified admin required');
 const admins=await request(c,`/rest/v1/admins?select=user_id&user_id=eq.${encodeURIComponent(user.id)}`);if(admins.length!==1)throw Error('Administrator authorization required');
 const r=await request(c,'/rest/v1/rpc/launch_readiness',{method:'POST',body:{}});if(!r?.billing_approved||!r.sellable_products||r.products_missing_hsn||!r.active_zones||r.unmapped_zones||(!prepaid&&!r.cod_zones))throw Error('Approved sellable products, billing, delivery and at least one payment method required');
 if(prepaid&&!prepaidAvailable())throw Error('Selected prepaid provider is not available for commercial checkout. Cashfree sandbox is isolated.');
 if(fulfillment&&(process.env.SHIPROCKET_ENABLED!=='true'||!process.env.SHIPROCKET_PICKUP_LOCATION||!/^\d{6}$/.test(process.env.SHIPROCKET_PICKUP_PINCODE||'')||!r.package_profiles))throw Error('Approved Shiprocket pickup and package rules required');
 if(prepaid||fulfillment){const checks=await providerHealth();for(const name of [...(prepaid?['Razorpay']:[]),...(fulfillment?['Shiprocket']:[])])if(checks.find(x=>x.service===name)?.status!=='API responding')throw Error(name+' read-only connection check failed');}
 await request(c,'/rest/v1/rpc/activate_commerce_workspace',{method:'POST',body:{actor:user.id,prepaid,fulfillment}});console.log('Approved checkout and selected automation policies activated. Keep the worker running. This command does not itself prove a successful external transaction.');
}catch(e){console.error('Activation stopped:',e.message);process.exitCode=1;}
