export type Outcome='done'|'accepted'|'idle'|'disabled'|'busy'|'retry'|'review'|'failed'|'deferred'|'pending'|'checked';
export type StepRecord={name:string;outcome:Outcome;ms:number};
export function classifyResult(result:unknown):Outcome{
 if(result===true)return 'done';if(result===false||result===0)return 'idle';if(typeof result==='number'&&result>0)return 'done';
 const status=typeof result==='object'&&result!==null&&'status' in result?String(result.status):'';
 if(status==='captured'||status==='processed'||status==='approved'||status==='booked'||status==='delivered'||status==='skipped')return 'done';
 if(status==='review required'||status==='manual'||status==='exception')return 'review';
 if(['done','accepted','idle','disabled','busy','retry','review','failed','deferred','pending','checked'].includes(status))return status as Outcome;
 // A query or procedure with no evidence of a completed job is only a check.
 return 'checked';
}
export async function executeStep(name:string,fn:()=>Promise<unknown>,deadline:number,clock=Date.now):Promise<StepRecord>{const start=clock();if(start>=deadline)return {name,outcome:'deferred',ms:0};try{return {name,outcome:classifyResult(await fn()),ms:Math.max(0,clock()-start)};}catch{return {name,outcome:'failed',ms:Math.max(0,clock()-start)};}}
export function summarizeSteps(steps:StepRecord[]){return {completed:steps.filter(s=>s.outcome==='done'||s.outcome==='accepted').length,exceptions:steps.filter(s=>s.outcome==='failed'||s.outcome==='review').length,skipped:steps.filter(s=>s.outcome==='deferred').length,idle:steps.filter(s=>['idle','disabled','busy','checked'].includes(s.outcome)).length,pending:steps.filter(s=>s.outcome==='retry'||s.outcome==='pending').length,steps};}

export function rotateTasks<T>(tasks:readonly T[],lane:number):T[]{if(!tasks.length)return [];if(!Number.isSafeInteger(lane)||lane<0)throw Error('Invalid worker lane');const start=lane%tasks.length;return [...tasks.slice(start),...tasks.slice(0,start)];}
