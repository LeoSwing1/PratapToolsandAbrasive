import {runAutomation} from '../../../../lib/automation';import {timingSafeEqual} from 'node:crypto';
export const maxDuration=60;
export const dynamic='force-dynamic';
export async function GET(req:Request){const secret=process.env.CRON_SECRET;const got=req.headers.get('authorization')||'';const expected='Bearer '+secret;if(!secret||Buffer.byteLength(got)!==Buffer.byteLength(expected)||!timingSafeEqual(Buffer.from(got),Buffer.from(expected)))return new Response(null,{status:401});try{return Response.json(await runAutomation(),{headers:{'Cache-Control':'private, no-store'}})}catch{return new Response(null,{status:503})}}
