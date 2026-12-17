import {verifyCashfreeSignature} from '../../../../lib/cashfree-verification';
import {sandboxLabEnabled,sandboxWebhookRun} from '../../../../lib/cashfree-lab-core';
import {getLabRun,verifyLabRun} from '../../../../lib/cashfree-lab';
export const dynamic='force-dynamic';
export async function POST(req:Request){
 if(!sandboxLabEnabled()||process.env.CASHFREE_SANDBOX_WEBHOOK_ENABLED!=='true')return new Response(null,{status:404});
 // Verify the untouched bytes before parsing. No payload or secret is logged.
 if(Number(req.headers.get('content-length'))>65536)return new Response(null,{status:413});
 const raw=Buffer.from(await req.arrayBuffer());if(raw.length>65536)return new Response(null,{status:413});
 const ts=req.headers.get('x-webhook-timestamp')??'',sig=req.headers.get('x-webhook-signature')??'';
 if(!verifyCashfreeSignature(raw,ts,sig,process.env.CASHFREE_SANDBOX_CLIENT_SECRET?.trim()??''))return new Response(null,{status:401});
 let body:unknown;try{body=JSON.parse(raw.toString('utf8'));}catch{return new Response(null,{status:400});}
 const run=sandboxWebhookRun(body);if(!run)return Response.json({ignored:true});
 try{if(!await getLabRun(run))return Response.json({ignored:true});const r=await verifyLabRun(run,undefined,true);return r.status==='verified-sandbox'?Response.json({received:true}):new Response(null,{status:503});}catch{return new Response(null,{status:503});}
}
