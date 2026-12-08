import {readFileSync,writeFileSync,renameSync,existsSync,lstatSync,unlinkSync} from 'node:fs';
import {automationPrerequisites} from '../src/lib/automation-readiness.ts';
import {ask} from './terminal-input.mjs';
import {updateAutomationFlags} from './automation-env.mjs';
import {parseEnv} from 'node:util';
const path='.env.local';
const args=process.argv.slice(2);if(args.some(x=>x!=='--enable-ready'))throw Error('Use automation:configure or automation:configure -- --enable-ready');
if(!existsSync(path)||!lstatSync(path).isFile()||lstatSync(path).isSymbolicLink())throw Error('Expected a regular private .env.local file');
const original=readFileSync(path,'utf8'),fileEnv=parseEnv(original);
const {gates,razor}=automationPrerequisites(fileEnv);
for(const g of gates)console.log(`${g.label}: ${g.missing.length?'BLOCKED ('+g.missing.join(', ')+')':g.enabled?'ENABLED (live verification separate)':'READY FOR APPROVAL'}`);
console.log('Payment recovery: '+(razor.length?'BLOCKED ('+razor.join(', ')+')':'Configured; no extra switch'));
console.log('Database policies: approve GST billing and fulfillment in /admin/automation or /admin/launch. No database or checkout changes made here.');
if(args.includes('--enable-ready')){
 const candidates=gates.filter(g=>!g.enabled&&!g.missing.length);
 if(!candidates.length){console.log('No additional configured features eligible for activation.');process.exit(0);}
 console.log('\nEligible switches: '+candidates.map(g=>g.flag).join(', '));
 console.log('Enable only after testing provider accounts, confirming client authorization, physical packing/printing and applicable consent. Existing eligible jobs may execute when you restart. Type the exact flag names separated by spaces, or ALL for the full eligible list; blank cancels.');
 const selection=await ask('Switches to enable:');
 if(!selection){console.log('No changes made.');process.exit(0);}
 const requested=selection==='ALL'?candidates.map(g=>g.flag):[...new Set(selection.split(/\s+/))];
 if(requested.some(k=>!candidates.some(g=>g.flag===k)))throw Error('Selection includes a blocked or unknown switch; nothing changed.');
 if(await ask('Confirm the selected services are tested and approved (type ENABLE):')!=='ENABLE'){console.log('No changes made.');process.exit(0);}
 if(readFileSync(path,'utf8')!==original)throw Error('Environment file changed during approval; rerun the command');
 const parent={CUSTOMER_INVOICE_EMAILS:'NOTIFICATIONS_ENABLED',OWNER_INVOICE_ATTACHMENTS:'OWNER_NOTIFICATIONS_ENABLED',OWNER_DAILY_REPORT_ENABLED:'OWNER_NOTIFICATIONS_ENABLED',AUTO_PICKUP_ENABLED:'SHIPROCKET_ENABLED',REVERSE_SHIPPING_ENABLED:'SHIPROCKET_ENABLED',CHECKOUT_REQUIRE_LIVE_SERVICEABILITY:'SHIPROCKET_ENABLED'};
 for(const key of requested){const dependency=parent[key];if(dependency&&fileEnv[dependency]!=='true'&&!requested.includes(dependency))throw Error('Select '+dependency+' together with '+key+'; nothing changed');}
 const raw=updateAutomationFlags(original,requested);
 const temp=path+'.automation-'+process.pid+'.tmp';try{writeFileSync(temp,raw,{flag:'wx',mode:0o600});renameSync(temp,path);}catch(e){if(existsSync(temp))unlinkSync(temp);throw e;}
 console.log('Updated '+requested.length+' approved feature switches. All other credentials preserved. Restart app and worker to load changes.');
}
