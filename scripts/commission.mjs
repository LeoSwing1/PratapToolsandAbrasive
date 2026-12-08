import {existsSync,readdirSync} from 'node:fs';import {spawn} from 'node:child_process';import {once} from 'node:events';import {randomBytes} from 'node:crypto';
import {setTimeout as sleep} from 'node:timers/promises';import {ask,saveMissingEnv} from './terminal-input.mjs';import {config,request} from './supabase-admin.mjs';import {connectDatabase,migrate} from './db-migrate.mjs';import {loadSeed,seedCommerce} from './seed-commerce.mjs';
const args=process.argv.slice(2),migrateOnly=args.includes('--migrate-only'),seedOnly=args.includes('--seed-only');const adoption=args.find(a=>a.startsWith('--adopt-through='));const adopt=adoption===undefined?undefined:Number(adoption.split('=')[1]);
if(args.some(a=>!['--migrate-only','--seed-only','--no-start','--confirm-seed'].includes(a)&&!/^--adopt-through=\d+$/.test(a))||migrateOnly&&seedOnly)throw Error('Unsupported setup arguments');
function load(){if(existsSync('.env.local'))process.loadEnvFile('.env.local');}
async function nodeScript(file,more=[],env=process.env){const child=spawn(process.execPath,[file,...more],{stdio:'inherit',env});const [code]=await once(child,'exit');if(code!==0)throw Error(file+' exited unsuccessfully');}
async function supply(key,label,{secret=true}={}){if(process.env[key]?.trim())return;const value=await ask(label,{secret});if(!value)throw Error(key+' required');saveMissingEnv('.env.local',key,value);process.env[key]=value;}
async function adminActor(c,api){
 let email=process.env.PT_ADMIN_EMAIL?.trim().toLowerCase();if(!email)email=(await ask('Authorized administrator email:')).toLowerCase();if(!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email))throw Error('Valid administrator email required');
 let u=(await c.query('SELECT id,email_confirmed_at FROM auth.users WHERE lower(email)=$1',[email])).rows;
 if(u.length>1)throw Error('Ambiguous administrator email');
 if(!u.length){if(seedOnly)throw Error('Create authorized administrator using npm run setup first');if(await ask('Confirm you control this email and authorize creating this administrator (type CREATE):')!=='CREATE')throw Error('Administrator creation not authorized');const pwd=await ask('New administrator password (at least 12 characters; hidden):',{secret:true});if(pwd.length<12||pwd.length>72||Buffer.byteLength(pwd)>72)throw Error('Password must contain 12–72 characters and at most 72 bytes');if(pwd!==await ask('Repeat password (hidden):',{secret:true}))throw Error('Passwords differ');await request(api,'/auth/v1/admin/users',{method:'POST',body:{email,password:pwd,email_confirm:true}});u=(await c.query('SELECT id,email_confirmed_at FROM auth.users WHERE lower(email)=$1',[email])).rows;}
 if(u.length!==1||!u[0].email_confirmed_at)throw Error('Administrator account must be verified first');const id=u[0].id;
 if(!(await c.query('SELECT 1 FROM public.admins WHERE user_id=$1',[id])).rowCount){if(await ask('Authorize administrator access for '+email+' (type GRANT):')!=='GRANT')throw Error('Administrator grant not authorized');await c.query('INSERT INTO public.admins(user_id) VALUES($1) ON CONFLICT DO NOTHING',[id]);}
 console.log('Verified administrator access.');return id;
}
let client;try{
 if(!existsSync('.env.local'))await nodeScript('scripts/setup-local.mjs');load();
 await supply('NEXT_PUBLIC_SUPABASE_URL','Supabase project URL:',{secret:false});
 if(!process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY?.trim()&&!process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY?.trim())await supply('NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY','Supabase publishable (or anon) API key:');
 if(!process.env.SUPABASE_SERVICE_ROLE_KEY?.trim()&&!process.env.SUPABASE_SECRET_KEY?.trim())await supply('SUPABASE_SECRET_KEY','Supabase server secret (or service-role) key:');
 if(!process.env.CRON_SECRET?.trim()){const value=randomBytes(32).toString('hex');saveMissingEnv('.env.local','CRON_SECRET',value);process.env.CRON_SECRET=value;}
 if(process.env.CRON_SECRET.length<32)throw Error('Existing CRON_SECRET is too short; replace privately before starting.');
 const api=config();const dbUrl=process.env.DATABASE_URL?.trim()||await ask('Supabase direct/session-pooler PostgreSQL URL (hidden):',{secret:true});
 // The DB password is not saved by this script. Use the private setup environment if desired.
 client=await connectDatabase(dbUrl,api.url);const result=await migrate(client,{adopt});console.log('Database migration version:',result.version,'; newly applied:',result.applied);
 if(migrateOnly){await client.end();client=undefined;console.log('Migration completed.');}
 else{
 const actor=await adminActor(client,api);const batch=loadSeed();if(batch){console.log(`Approved data found: ${batch.products.length} products, ${batch.delivery.length} delivery zones, ${batch.policy.packages?.length??0} measured packages.`);if(!args.includes('--confirm-seed')&&await ask('Confirm these actual business records and policies are approved (type IMPORT):')!=='IMPORT')throw Error('Seed not authorized');const r=await seedCommerce(client,actor,batch);console.log(r.skipped?'Seed batch already applied; no stock reset.':'Seed committed:',r);}else if(seedOnly)throw Error('No approved files in seed-data/');else console.log('No seed data supplied. The live catalogue remains unchanged; no samples inserted.');
 await client.end();client=undefined;
 if(!seedOnly){let ready=false;for(let i=0;i<10;i++){try{ready=await request(api,'/rest/v1/rpc/commerce_runtime_ready',{method:'POST',body:{}})===true;if(ready)break;}catch{}await sleep(1000);}if(!ready)throw Error('PostgREST schema not ready; verify migrations and API access.');await nodeScript('scripts/preflight.mjs');await nodeScript('--experimental-strip-types',['--test',...readdirSync('tests').filter(n=>n.endsWith('.test.mjs')).map(n=>'tests/'+n)]);await nodeScript('--experimental-strip-types',['scripts/verify-pdf.mjs']);await nodeScript('node_modules/next/dist/bin/next',['typegen']);await nodeScript('node_modules/typescript/bin/tsc',['--noEmit']);await nodeScript('node_modules/next/dist/bin/next',['build']);console.log('Production build completed.');if(!args.includes('--no-start'))await nodeScript('scripts/start-local.mjs',['--production']);}
 }
}catch(e){console.error('Setup stopped:',e?.code&&/^[0-9A-Z]{5}$/.test(e.code)?'Database error '+e.code+'; review failed operation and schema. The failed transaction rolls back; earlier completed setup steps are retained.':String(e?.message||'Unknown setup error').replace(/postgres(?:ql)?:\/\/[^\s]+/gi,'[redacted connection URL]'));process.exitCode=1;}finally{if(client)await client.end().catch(()=>{});}
