// Safe endpoint readiness check. Does not run a simulated operation or send credentials.
const url=new URL(process.env.APP_ORIGIN||'http://localhost:3000');
if(url.protocol!=='http:'||!['localhost','127.0.0.1'].includes(url.hostname)||url.pathname!=='/'||url.username||url.password||url.search||url.hash)throw Error('Use a local development APP_ORIGIN.');
let failed=0;
async function check(label,path,method,expected){try{const r=await fetch(url.origin+path,{method,redirect:'manual',cache:'no-store',signal:AbortSignal.timeout(12000)});if(!expected.includes(r.status))throw Error('HTTP '+r.status+' expected '+expected.join('/'));console.log('PASS '+label+' (HTTP '+r.status+')');}catch(e){failed++;console.error('FAIL '+label+': '+e.message);}}
await check('Storefront responds','/','GET',[200]);
await check('Owner login responds','/admin/login','GET',[200]);
await check('Operations login responds','/staff','GET',[200]);
await check('Live worker denies unauthenticated requests','/api/operations/run','GET',[401]);
const auto=process.env.PT_WORKFLOW_TEST_ENABLED==='true'&&process.env.PT_TRAINING_AUTO_ENABLED==='true';
await check('Test worker denies unauthenticated requests or is disabled','/api/training/run','POST',auto?[401]:[404]);
await check('Training documents require authorization or are disabled','/api/training/document?id=00000000-0000-4000-8000-000000000000','GET',[403,404]);
console.log('Read-only local HTTP checks only. Sign in with both accounts and complete a training scenario to verify role sessions and database writes.');process.exitCode=failed?1:0;
