import Link from 'next/link';
import {cookies} from 'next/headers';
import {redirect} from 'next/navigation';
import {accessibleOrders} from '../../lib/order-access';
import {lookupOrder} from '../../lib/order-lookup';
import {SHIPROCKET_TRACKING_HOME} from '../../lib/carrier-tracking-link';
import {TRACK_COOKIE,withTrack} from '../../lib/track-token';
import {refreshGuestTracking} from '../../lib/guest-tracking-refresh';
import Icon from '../icons';

export const dynamic='force-dynamic';

/* No store account is required to track an order. The customer proves they hold the order with
   the printed order number (or the AWB) plus the mobile number recorded on it; the server then
   pulls the current status from Shiprocket and opens the filled-in tracking view. */
async function find(f:FormData){
 'use server';
 const result=await lookupOrder(String(f.get('reference')??''),String(f.get('mobile')??''));
 if(!result.ok)return redirect('/track?notice='+encodeURIComponent(result.reason));
 const jar=await cookies();
 jar.set(TRACK_COOKIE,withTrack(jar.get(TRACK_COOKIE)?.value,result.orderId),
  {httpOnly:true,sameSite:'lax',secure:process.env.NODE_ENV==='production',path:'/track',maxAge:60*60});
 // Refresh from the carrier so the page the customer lands on is already filled in.
 try{await refreshGuestTracking(result.orderId)}catch{/* an unassigned AWB or a provider outage must not block the view */}
 redirect('/track/'+result.orderId);
}

export default async function Track({searchParams}:{searchParams:Promise<{notice?:string}>}){
 const {notice}=await searchParams;
 let orders:Awaited<ReturnType<typeof accessibleOrders>>=[];
 let unavailable=false;
 try{orders=await accessibleOrders()}catch{unavailable=true}
 return <main className="pt-account pt-track-page">
  <Link href="/">← Store</Link>
  <h1>Track your order</h1>
  <p className="pt-muted">No account needed. Enter the order number from your confirmation (or the AWB from your dispatch message) with the mobile number used on the order.</p>
  {notice&&<p role="alert" className="pt-error">{notice}</p>}
  <article className="pt-track-lookup">
   <form action={find} className="pt-track-form">
    <label>Order number or AWB
     <input name="reference" required maxLength={40} autoComplete="off" placeholder="e.g. 7F3A91C2 or 1234567890123"/>
    </label>
    <label>Mobile number on the order
     <input name="mobile" required maxLength={16} inputMode="tel" autoComplete="tel" placeholder="10-digit mobile"/>
    </label>
    <button className="pt-primary" type="submit"><Icon name="truck" size={17}/> Track my order</button>
   </form>
   <p className="pt-muted">We check the courier for the latest scan and open the tracking page for you.</p>
  </article>
  <h2>Orders available in this browser</h2>
  {unavailable
   ?<p role="alert">Order service is temporarily unavailable.</p>
   :orders.length
    ?orders.map(o=><article key={o.id}>
      <Link href={'/track/'+o.id}>Order {o.id.slice(0,8).toUpperCase()} →</Link>
      <p>{new Date(o.created_at).toLocaleDateString('en-IN',{timeZone:'Asia/Kolkata'})} · {o.status} · ₹{(Number(o.total_paise)/100).toFixed(2)}</p>
     </article>)
    :<p>No orders yet in this browser. Use the form above with your order number and mobile.</p>}
  <article>
   <h2>Carrier portal</h2>
   <p>You can also check an AWB directly on the courier&apos;s own tracking portal.</p>
   <a href={SHIPROCKET_TRACKING_HOME} rel="noreferrer" target="_blank">Open Shiprocket tracking ↗</a>
  </article>
 </main>;
}
