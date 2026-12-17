/* Customer-facing order timeline.

   Pure: it turns the order, its invoice, its shipment and the stored courier scans into the
   sequence a customer understands. It invents nothing. A step is only 'done' when something in
   the database says it happened, and it carries that record's own timestamp; everything after
   the furthest real event is 'pending' with no time against it.

   Courier scans come from shipment_status_events, written by the Shiprocket tracking poll. If
   the courier has sent nothing, the transit steps stay pending rather than being guessed from
   how long ago the parcel was dispatched. */

export type TimelineState='done'|'current'|'pending'|'problem';
export type TimelineStep={key:string;label:string;state:TimelineState;at?:string;detail?:string};

export type TimelineInput={
 order:{status?:string|null;created_at?:string|null;payment_method?:string|null;payment_status?:string|null};
 invoice?:{number?:string|null;issued_at?:string|null}|null;
 shipment?:{awb?:string|null;courier?:string|null;delivery_status?:string|null;
            packed_at?:string|null;dispatched_at?:string|null}|null;
 events?:{status?:string|null;observed_at?:string|null;description?:string|null}[]|null;
};

const ORDER:{key:string;label:string}[]=[
 {key:'confirmed',label:'Confirmed'},
 {key:'processing',label:'Processing'},
 {key:'packed',label:'Packed'},
 {key:'dispatched',label:'Dispatched'},
 {key:'in_transit',label:'In transit'},
 {key:'out_for_delivery',label:'Out for delivery'},
 {key:'delivered',label:'Delivered'}
];

/* Courier vocabularies vary; map only what we recognise and ignore the rest rather than
   inventing a stage for an unknown scan. */
function stepForEvent(status:string):string|null{
 const s=status.toLowerCase().replace(/[\s-]+/g,'_');
 if(/(^|_)delivered$/.test(s))return 'delivered';
 if(s.includes('out_for_delivery'))return 'out_for_delivery';
 if(s.includes('in_transit')||s.includes('intransit')||s.includes('shipped')||s.includes('reached')||s.includes('picked'))return 'in_transit';
 if(s.includes('pickup')||s.includes('manifest')||s.includes('dispatch'))return 'dispatched';
 if(s.includes('packed'))return 'packed';
 return null;
}

/* A scan that means the parcel is not progressing normally. These never mark a stage complete. */
export function exceptionEvent(status:string){
 const s=status.toLowerCase().replace(/[\s-]+/g,'_');
 return s.includes('rto')||s.includes('undelivered')||s.includes('exception')||
        s.includes('cancel')||s.includes('lost')||s.includes('damaged')||s.includes('returned');
}

export function orderTimeline(input:TimelineInput):TimelineStep[]{
 const {order,invoice,shipment,events}=input;
 const reached=new Map<string,string|undefined>();   // step key -> timestamp of the real record
 const detail=new Map<string,string>();

 const cancelled=order.status==='cancelled';

 // 1. Confirmed — the order exists.
 if(order.created_at)reached.set('confirmed',order.created_at);

 // 2. Processing — paid (or COD confirmed), or an invoice has been issued.
 const paid=order.payment_status==='paid'||(order.payment_method==='cod'&&order.status==='confirmed');
 if(paid)reached.set('processing',invoice?.issued_at??undefined);
 if(invoice?.number){
  reached.set('processing',invoice.issued_at??reached.get('processing'));
  detail.set('processing','Invoice '+invoice.number);
 }

 // 3/4. Packed and dispatched — recorded on the shipment, not inferred from the AWB existing.
 if(shipment?.packed_at)reached.set('packed',shipment.packed_at);
 if(shipment?.dispatched_at)reached.set('dispatched',shipment.dispatched_at);
 if(shipment?.awb)detail.set('dispatched',(shipment.courier?shipment.courier+' · ':'')+'AWB '+shipment.awb);

 // 5-7. Courier scans, oldest first so the earliest scan of a stage is the one shown.
 const scans=[...(events??[])]
  .filter(e=>typeof e?.status==='string')
  .sort((a,b)=>String(a.observed_at??'').localeCompare(String(b.observed_at??'')));
 let problem:TimelineStep|null=null;
 for(const scan of scans){
  const status=String(scan.status);
  if(exceptionEvent(status)){
   problem={key:'exception',label:humanise(status),state:'problem',
    at:scan.observed_at??undefined,detail:scan.description??undefined};
   continue;
  }
  const step=stepForEvent(status);
  if(step&&!reached.has(step)){
   reached.set(step,scan.observed_at??undefined);
   if(scan.description)detail.set(step,scan.description);
  }
 }

 // A later stage implies the earlier ones, even when a courier skipped a scan.
 const lastIndex=ORDER.reduce((max,step,i)=>reached.has(step.key)?i:max,-1);
 if(shipment?.delivery_status==='delivered'&&lastIndex<ORDER.length-1)reached.set('delivered',undefined);
 const furthest=ORDER.reduce((max,step,i)=>reached.has(step.key)?i:max,-1);

 const steps=ORDER.map((step,i)=>{
  const at=reached.get(step.key);
  const state:TimelineState=i<furthest?'done'
   :i===furthest?(i===ORDER.length-1?'done':'current')
   :'pending';
  return {key:step.key,label:step.label,state,
   ...(at?{at}:{}),...(detail.has(step.key)?{detail:detail.get(step.key)}:{})};
 });

 if(cancelled)return [...steps.filter(s=>s.state!=='pending'),
  {key:'cancelled',label:'Cancelled',state:'problem',detail:'This order was cancelled.'}];
 return problem?[...steps,problem]:steps;
}

function humanise(status:string){
 const s=status.replace(/[_-]+/g,' ').trim();
 return s.charAt(0).toUpperCase()+s.slice(1).toLowerCase();
}
