import {session} from '../../../lib/db';
import {portalAllowed} from '../../../lib/auth-recovery';
import {redirect} from 'next/navigation';
import Link from 'next/link';
export const dynamic='force-dynamic';export const metadata={referrer:'no-referrer' as const,robots:{index:false,follow:false}};
export default async function ConfirmEmail({searchParams}:{searchParams:Promise<{token_hash?:string;code?:string}>}){
 const q=await searchParams;
 // Existing default Supabase PKCE templates continue to work in the original browser.
 if(typeof q.code==='string'&&q.code.length>0&&q.code.length<2048)redirect('/auth/verify?code='+encodeURIComponent(q.code));
 const token=typeof q.token_hash==='string'&&q.token_hash.length<=512?q.token_hash:'';
 async function verify(){'use server';let ok=false;try{if(token){const s=await session();const r=await s.auth.verifyOtp({type:'email',token_hash:token});try{ok=!r.error&&!!r.data.user?.email_confirmed_at&&await portalAllowed(r.data.user.id,'account')}catch{ok=false}if(!ok&&r.data.user)await s.auth.signOut({scope:'local'});}}catch{}redirect(ok?'/account?notice=verified':'/account/resend-verification?notice=invalid');}
 return <section className="pt-account"><Link href="/account">← Customer sign in</Link><h1>Confirm your email</h1><p>Verify the email address for your NEW PRATAP TOOL &amp; ABRASIVE customer account. This confirmation works on a different device when the token-hash email template is configured.</p>{token?<form action={verify}><button>Verify email securely</button></form>:<p>No confirmation token. <Link href="/account/resend-verification">Request a new link</Link>.</p>}</section>;
}
