import {eligibleSteps,labelTrainingDocuments} from './training-core.ts';
import {advanceTest,DUMMY_PROVIDER,type TestState,type TestAction} from './workflow-test-core.ts';
export type WorkerRun={id:string;created_by:string;state:TestState;revision:number};
export type WorkerTransition={id:string;authorizer:string;revision:number;action:TestAction;state:TestState};
export function automaticTrainingEnabled(env:Record<string,string|undefined>){
 if(env.NODE_ENV!=='development'||env.PT_WORKFLOW_TEST_ENABLED!=='true'||env.PT_TRAINING_AUTO_ENABLED!=='true')return false;
 try{const u=new URL(env.APP_ORIGIN??'');return u.protocol==='http:'&&['localhost','127.0.0.1'].includes(u.hostname)&&u.pathname==='/'&&!u.username&&!u.password&&!u.search&&!u.hash;}catch{return false;}
}
export function nextTrainingTransition(run:WorkerRun):WorkerTransition|null{
 const step=eligibleSteps(run.state,'owner').find(x=>x.actor==='worker');
 if(!step)return null;
 return {id:run.id,authorizer:run.created_by,revision:run.revision,action:step.action,state:labelTrainingDocuments(advanceTest(run.state,'worker',step.action,DUMMY_PROVIDER),step.action,run.id)};
}
// One eligible provider action per scenario per cycle. Compare-and-swap is enforced by persistence.
export async function processTrainingBatch(runs:WorkerRun[],commit:(transition:WorkerTransition)=>Promise<'done'|'stale'|'failed'>){
 const result={completed:0,idle:0,stale:0,failed:0};
 for(const run of runs.slice(0,20)){try{const next=nextTrainingTransition(run);if(!next){result.idle++;continue;}const outcome=await commit(next);if(outcome==='done')result.completed++;else if(outcome==='stale')result.stale++;else result.failed++;}catch{result.failed++;}}
 return result;
}
