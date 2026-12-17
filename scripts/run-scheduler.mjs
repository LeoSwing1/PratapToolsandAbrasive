import {setTimeout as sleep} from 'node:timers/promises';
import {validateOrigin} from '../print-agent/core.mjs';
import {schedulerOptions,validateCycle,advanceDelay,cycleSignature,describeCycle,shouldLog} from './scheduler-policy.mjs';
const origin=validateOrigin(process.env.APP_ORIGIN),secret=process.env.CRON_SECRET;
if(!secret||secret.length<32)throw Error('Configure CRON_SECRET (at least 32 characters)');
const options=schedulerOptions(process.env),stopController=new AbortController();
for(const signal of ['SIGINT','SIGTERM'])process.on(signal,()=>stopController.abort());
let delay=options.interval,lastSignature='',lastLog=0;
console.log(`NEW PRATAP TOOL & ABRASIVE scheduler active (${options.level}; ${options.interval/1000}–${options.max/1000}s adaptive polling). Full cycle history is stored in the admin workspace.`);
while(!stopController.signal.aborted){
 let cycle;
 try{
  const r=await fetch(origin+'/api/operations/run',{headers:{Authorization:'Bearer '+secret},cache:'no-store',signal:AbortSignal.timeout(70000),redirect:'error'});
  if(!r.ok)cycle={kind:'error',code:'HTTP '+r.status};else cycle=validateCycle(await r.json());
 }catch{cycle={kind:'error',code:'connection or response invalid'};}
 delay=advanceDelay(delay,cycle,options);
 const signature=cycleSignature(cycle),now=Date.now();
 if(shouldLog(cycle,signature,lastSignature,now-lastLog,options)){
  const output=cycle.kind==='error'||cycle.kind==='cycle'&&cycle.exceptions?console.error:console.log;
  output(new Date(now).toISOString(),describeCycle(cycle,delay));
  if(options.level==='verbose'&&cycle.kind==='cycle')output(cycle.steps);
  lastLog=now;lastSignature=signature;
 }
 if(!stopController.signal.aborted)await sleep(delay,undefined,{signal:stopController.signal}).catch(e=>{if(e.name!=='AbortError')throw e;});
}
