import Link from 'next/link';
import {notFound} from 'next/navigation';
import {accessibleOrder} from '../../../../lib/order-access';
import {db} from '../../../../lib/db';
import Icon from '../../../icons';
import PaymentCelebration from './celebration';

export const dynamic='force-dynamic';
export const metadata={title:'Payment status | NEW PRATAP TOOL & ABRASIVE'};

const money=(n:number)=>new Intl.NumberFormat('en-IN',{style:'currency',currency:'INR'}).format(n/100);

/* Payment outcome screen.

   Everything shown here comes from the stored order, never from the query string: `state` only
   chooses the wording while the provider result is still settling. If the order says paid, the
   paid screen is shown whatever the URL claims, and if it does not, no success is implied. */
export default async function PaymentStatus({params,searchParams}:{
 params:Promise<{id:string}>;searchParams:Promise<{state?:string}>}){
 const {id}=await params;
 const {state}=await searchParams;
 if(!/^[0-9a-f-]{36}$/i.test(id))notFound();

 const order=await accessibleOrder(id).catch(()=>null);
 if(!order)return <main className="pt-account pt-payment-screen">
  <h1>We cannot open this order here</h1>
  <p className="pt-muted">For your security an order opens only in the browser that placed it, or
   after you confirm its number and mobile.</p>
  <p><Link className="ap-btn ap-btn-red" href="/track">Find my order</Link></p>
 </main>;

 let invoiceNumber:string|null=null;
 try{const r=await db().from('invoices').select('number').eq('order_id',id).maybeSingle();
  invoiceNumber=r.error?null:(r.data?.number??null)}catch{invoiceNumber=null}
 const paid=order.payment_status==='paid'||order.payment_method==='cod'&&order.status==='confirmed';
 const view:'paid'|'pending'|'failed'=paid?'paid':state==='failed'?'failed':'pending';
 const reference=id.slice(0,8).toUpperCase();

 return <main className="pt-account pt-payment-screen" data-view={view}>
  {view==='paid'&&<PaymentCelebration/>}

  <div className="pt-payment-crest" data-view={view} aria-hidden="true">
   <Icon name={view==='paid'?'check':view==='failed'?'close':'support'} size={34} strokeWidth={2.6}/>
  </div>

  <h1>{view==='paid'?'Thank you for shopping!'
     :view==='failed'?'Payment was not completed'
     :'Payment is still being confirmed'}</h1>

  {view==='paid'&&<p className="pt-payment-thanks">Thank you for shopping with NEW PRATAP TOOL &amp; ABRASIVE. We appreciate your business and look forward to serving you again.</p>}

  <p className="pt-payment-lede">
   {view==='paid'
    ?order.payment_method==='cod'
      ?'Your order is confirmed. Please keep the exact amount ready for the delivery agent.'
      :'Your payment is confirmed against the provider record and your order is being prepared.'
    :view==='failed'
      ?'No money has been captured for this attempt. You can try again from your order; nothing is charged twice.'
      :'We have not yet received a confirmed result from the payment provider. Do not pay again — if money has left your account it will be matched to this order automatically.'}
  </p>

  <dl className="pt-payment-facts">
   <div><dt>Order reference</dt><dd>{reference}</dd></div>
   <div><dt>Order total</dt><dd>{money(Number(order.total_paise))}</dd></div>
   <div><dt>Payment method</dt><dd>{order.payment_method==='cod'?'Cash on delivery':'Online payment'}</dd></div>
   <div><dt>Status</dt><dd>{order.status}{order.payment_method!=='cod'&&` · ${order.payment_status}`}</dd></div>
   {invoiceNumber&&<div><dt>Invoice</dt><dd>{invoiceNumber}</dd></div>}
  </dl>

  <div className="pt-payment-actions">
   <Link className="ap-btn ap-btn-red" href={'/track/'+id}><Icon name="truck" size={16}/> Track this order</Link>
   {invoiceNumber
    ?<a className="ap-btn ap-btn-navy" href={'/api/customer/invoice/'+id}><Icon name="invoice" size={16}/> Download invoice</a>
    :<span className="ap-btn ap-btn-ghost" aria-disabled="true">Invoice issues once the order is billed</span>}
   {view==='failed'&&<Link className="ap-btn ap-btn-navy" href="/checkout"><Icon name="arrow" size={16}/> Try payment again</Link>}
   <Link className="ap-btn ap-btn-ghost" href="/shop">Continue shopping</Link>
  </div>

  <p className="pt-muted pt-payment-note">
   Keep reference <strong>{reference}</strong> for any question about this order. Payment results
   are confirmed against the provider record, never from this page alone.
  </p>
 </main>;
}
