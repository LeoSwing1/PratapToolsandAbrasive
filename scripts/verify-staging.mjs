import {existsSync,readFileSync,readdirSync} from 'node:fs';
import {connectDatabase} from './db-migrate.mjs';
if(existsSync('.env.local'))process.loadEnvFile('.env.local');
const production=process.env.NEXT_PUBLIC_SUPABASE_URL,staging=process.env.PT_STAGING_SUPABASE_URL,connection=process.env.PT_STAGING_DATABASE_URL;
if(!production||!staging||!connection||new URL(production).hostname===new URL(staging).hostname||!process.argv.includes('--confirm-disposable-staging'))throw Error('Set a separate PT_STAGING_SUPABASE_URL and PT_STAGING_DATABASE_URL privately, stop staging workers, and explicitly confirm the disposable staging project. Never run against production.');
const client=await connectDatabase(connection,staging);try{
 const files=readdirSync('tests/staging').filter(n=>n.endsWith('.sql')).sort();
 for(const f of files){const sql=readFileSync('tests/staging/'+f,'utf8');if(!/^\s*begin;/im.test(sql)||!/\brollback;\s*$/i.test(sql)||/^\s*commit;/im.test(sql))throw Error('Staging test must be rollback-only: '+f);try{await client.query(sql);console.log('PASS rollback-only SQL:',f);}catch(e){await client.query('ROLLBACK').catch(()=>{});console.error('FAIL SQL:',f,e.code??'unknown',e.message);process.exitCode=1;break;}}
}finally{await client.end();}
