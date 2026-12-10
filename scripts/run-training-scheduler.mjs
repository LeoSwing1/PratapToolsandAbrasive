import {setTimeout as sleep} from 'node:timers/promises';
import {validateOrigin} from '../print-agent/core.mjs';
const origin=validateOrigin(process.env.APP_ORIGIN),url=new URL(origin),secret=process.env.CRON_SECRET??'';
if(process.env.PT_WORKFLOW_TEST_ENABLED!=='true'||process.env.PT_TRAINING_AUTO_ENABLED!=='true'||process.env.NODE_ENV==='production'||url.protocol!=='http:'||!['localhost','127.0.0.1'].includes(url.hostname)||secret.length<32)throw Error('Training scheduler requires local development and explicit opt-in.');
const controller=new AbortController();for(const s of ['SIGINT','SIGTERM'])process.on(s,()=>controller.abort());
let last='',lastLog=0;console.log('TEST ONLY training scheduler active; no payment, carrier, email or printer calls.');
while(!controller.signal.aborted){let message='',failed=false;
 try{const r=await fetch(origin+'/api/training/run',{method:'POST',headers:{Authorization:'Bearer '+secret},cache:'no-store',redirect:'error',signal:AbortSignal.timeout(60000)});if(!r.ok)throw Error('HTTP '+r.status);const a=await r.json();if(a.status!=='checked'||!['completed','idle','stale','failed'].every(k=>Number.isSafeInteger(a[k])&&a[k]>=0))throw Error('Invalid result');message=`${a.completed} simulated actions · ${a.idle} waiting · ${a.stale} concurrent updates · ${a.failed} failed`;failed=!!a.failed;if(a.completed)last='';}catch(e){message='Training endpoint unavailable ('+(e.message?.startsWith('HTTP ')?e.message:'connection/response')+')';failed=true;}
 if(message!==last||Date.now()-lastLog>=300000){(failed?console.error:console.log)('[TEST ONLY] '+message);last=message;lastLog=Date.now();}
 await sleep(5000,undefined,{signal:controller.signal}).catch(e=>{if(e.name!=='AbortError')throw e;});
}
