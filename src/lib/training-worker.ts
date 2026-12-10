import 'server-only';
import {db} from './db';
import {automaticTrainingEnabled,processTrainingBatch,type WorkerRun} from './training-worker-core';
// Only synthetic training tables/RPCs. No live automation functions or provider SDKs are imported.
export async function runAutomaticTraining(){
 if(!automaticTrainingEnabled(process.env))return {status:'disabled' as const};
 const d=db();const result=await d.from('training_runs').select('id,created_by,state,revision').eq('closed',false).order('created_at').limit(20);
 if(result.error||!Array.isArray(result.data))throw Error('Training queue unavailable');
 const counts=await processTrainingBatch(result.data as WorkerRun[],async next=>{
  // The scenario creator remains the authorizing owner. The audit role is worker, not a human click.
  const r=await d.rpc('training_commit',{who:next.authorizer,role_name:'worker',rid:next.id,expected:next.revision,next_state:next.state,action_name:next.action});
  return r.error?'failed':r.data===true?'done':'stale';
 });return {status:'checked' as const,...counts};
}
