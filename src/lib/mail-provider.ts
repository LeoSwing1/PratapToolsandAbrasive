// Server-side adapter. Never import from a client component.
type Env = Record<string,string|undefined>;
type Mail = {from:string;to:string[];subject:string;text:string;html?:string;attachments?:{filename:string;content:string}[]};
export function mailProvider(env:Env=process.env){return (env.EMAIL_PROVIDER?.trim().toLowerCase()||'resend');}
export function mailConfigured(env:Env=process.env){const p=mailProvider(env);return !!env.NOTIFICATION_FROM?.trim()&&(p==='brevo'?!!env.BREVO_API_KEY?.trim()&&env.BREVO_API_KEY.trim()!=='0000000000':p==='resend'?!!env.RESEND_API_KEY?.trim()&&env.RESEND_API_KEY.trim()!=='0000000000':false);}
export async function sendTransactional(mail:Mail,eventId:string,env:Env=process.env,fetcher:typeof fetch=fetch):Promise<Response>{
 if(env.PT_PRIVATE_PREVIEW==='true'||env.VERCEL_ENV==='preview')throw Error('Email disabled in private preview');
 if(!mailConfigured(env))throw Error('Email provider not configured');
 const provider=mailProvider(env), from=mail.from.trim();
 if(from!==env.NOTIFICATION_FROM?.trim()||!mail.to.length||mail.to.some(x=>!/^\S+@[^\s@]+\.[^\s@]+$/.test(x)))throw Error('Invalid sender or recipient');
 const brevo=provider==='brevo';
 const body=brevo?{sender:{email:from,name:env.BREVO_SENDER_NAME?.trim()||'NEW PRATAP TOOL & ABRASIVE'},to:mail.to.map(email=>({email})),subject:mail.subject,textContent:mail.text,htmlContent:mail.html,attachment:mail.attachments?.map(x=>({name:x.filename,content:x.content})),headers:{'Idempotency-Key':eventId}}:mail;
 const headers:Record<string,string>={'Content-Type':'application/json',Accept:'application/json'};
 if(brevo)headers['api-key']=env.BREVO_API_KEY!.trim();else{headers.Authorization='Bearer '+env.RESEND_API_KEY!.trim();headers['Idempotency-Key']=eventId;}
 const response=await fetcher(brevo?'https://api.brevo.com/v3/smtp/email':'https://api.resend.com/emails',{method:'POST',headers,body:JSON.stringify(body),signal:AbortSignal.timeout(12000),redirect:'error'});
 // Do not retry ambiguous network failures; callers move them to review.
 if(!response.ok)return response;
 const result=await response.json(),id=brevo?result.messageId:result.id;
 if(typeof id!=='string'||!id.trim())throw Error('Provider acceptance not confirmed');
 return Response.json({id},{status:response.status});
}
