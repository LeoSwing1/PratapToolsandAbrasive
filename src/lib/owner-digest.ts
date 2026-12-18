import 'server-only';
import {db} from './db';import {checked} from './operations';import {mailConfigured,sendTransactional} from './mail-provider';import {dailyReportText} from './owner-digest-core';
export async function sendOwnerDailyReport(){
 const to=process.env.OWNER_NOTIFICATION_EMAIL?.trim(),from=process.env.NOTIFICATION_FROM?.trim();
 if(process.env.OWNER_DAILY_REPORT_ENABLED!=='true'||process.env.OWNER_NOTIFICATIONS_ENABLED!=='true'||!mailConfigured()||!to||!from||!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(to))return {status:'disabled'};
  /* The hour is the owner's to set; 20:00 IST is the default the business asked for. The gate
    lives in the database, not here, so the worker can run every ten minutes all day and still
    send exactly one report, in the evening, whichever instance happens to pick it up. */
 const hour=Number(process.env.OWNER_DAILY_REPORT_HOUR ?? 20);
 if(!Number.isInteger(hour)||hour<0||hour>23)return {status:'misconfigured'};
 const d=db(),rows=await checked(d.rpc('claim_owner_daily_report',{to_email:to,from_email:from,after_hour:hour})),job=rows?.[0];
 if(!job)return {status:'idle'};
 const finish=(patch:object)=>checked(d.from('owner_daily_reports').update({...patch,updated_at:new Date().toISOString()}).eq('report_day',job.report_day).eq('status','running'));
 try{if(job.recipient!==to||job.sender!==from)throw Error('Recipient configuration changed');const text=dailyReportText(job.snapshot);const r=await sendTransactional({from,to:[to],subject:'NEW PRATAP TOOL & ABRASIVE — Daily business summary '+job.report_day,text},'pt-daily-'+job.report_day);if(r.status===429&&job.attempts<3){await finish({status:'retry',next_attempt_at:new Date(Date.now()+job.attempts*300000).toISOString(),error:'Provider rate limited'});return {status:'retry'};}if(!r.ok)throw Error('Provider rejected report');const result=await r.json();if(typeof result.id!=='string'||!result.id)throw Error('Acceptance missing');await finish({status:'accepted',provider_id:result.id,error:null});return {status:'accepted'};}catch{await finish({status:'review',error:'Report send failed or uncertain; inspect provider before resend'});return {status:'review'};}
}
