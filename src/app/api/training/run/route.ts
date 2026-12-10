import {timingSafeEqual} from 'node:crypto';
import {automaticTrainingEnabled} from '../../../../lib/training-worker-core';
import {runAutomaticTraining} from '../../../../lib/training-worker';
export const dynamic='force-dynamic';export const maxDuration=60;
export async function POST(req:Request){
 if(!automaticTrainingEnabled(process.env))return new Response(null,{status:404});
 const secret=process.env.CRON_SECRET??'',got=Buffer.from(req.headers.get('authorization')??''),expected=Buffer.from('Bearer '+secret);
 if(secret.length<32||got.length!==expected.length||!timingSafeEqual(got,expected))return new Response(null,{status:401});
 try{return Response.json(await runAutomaticTraining(),{headers:{'Cache-Control':'private,no-store'}})}catch{return new Response(null,{status:503});}
}
