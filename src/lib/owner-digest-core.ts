/* The text of the 8:00 PM IST daily business summary. Pure: it is handed the snapshot the
   database built and returns the email body, so every figure and every wording rule is testable
   without a database or a mail provider.

   Two rules run through it, and both exist because getting them wrong misleads the owner about
   how much money the business actually has:

     - An uncollected COD order is NOT cash. It is reported on its own line, labelled as not yet
       collected, and never added to anything called "received".
     - Anything derived rather than banked is labelled as an estimate. Gross profit is not
       reported at all, because purchase cost is not in this snapshot and a guess would be worse
       than silence. */

type Stock={sku:string;name:string;stock:number};

export type DailySnapshot={
 sales_day:string; generated_at_ist?:string;
 /* Sales */
 orders_received:number; confirmed_orders:number; cancelled_orders:number; total_sales_paise:number;
 prepaid_orders:number; prepaid_value_paise:number; cod_orders:number; cod_value_paise:number;
 discount_paise:number; gst_collected_paise:number;
 /* Money */
 online_received_paise:number; cod_pending_paise:number; cod_collected_paise:number;
 refunded_paise:number; gateway_fee_paise:number;
 /* Operations */
 awaiting_packing:number; packed_today:number; dispatched_today:number; delivered_today:number;
 shipment_exceptions:number; needs_attention:number;
 /* Stock */
 active_products:number; units_sold:number; low_stock:number; out_of_stock:number;
 low_stock_items:Stock[];
};

const COUNTS=['orders_received','confirmed_orders','cancelled_orders','prepaid_orders','cod_orders',
 'awaiting_packing','packed_today','dispatched_today','delivered_today','shipment_exceptions',
 'needs_attention','active_products','units_sold','low_stock','out_of_stock'] as const;

const AMOUNTS=['total_sales_paise','prepaid_value_paise','cod_value_paise','discount_paise',
 'gst_collected_paise','online_received_paise','cod_pending_paise','cod_collected_paise',
 'refunded_paise','gateway_fee_paise'] as const;

const rupees=(paise:number)=>'INR '+(paise/100).toLocaleString('en-IN',{minimumFractionDigits:2,maximumFractionDigits:2});
const clean=(s:string)=>s.replace(/[\r\n]+/g,' ').trim();

export function dailyReportText(s:DailySnapshot){
 if(!/^\d{4}-\d{2}-\d{2}$/.test(s.sales_day))throw Error('Invalid report date');
 for(const k of [...COUNTS,...AMOUNTS])
  if(!Number.isSafeInteger(s[k])||s[k]<0)throw Error('Invalid report metric: '+k);
 if(!Array.isArray(s.low_stock_items)||s.low_stock_items.length>10)throw Error('Invalid stock summary');
 /* The cancelled count is part of what arrived, so it can never exceed it. A snapshot that says
    otherwise is wrong, and a wrong summary is worse than a late one. */
 if(s.cancelled_orders>s.orders_received)throw Error('Cancelled orders exceed orders received');
 if(s.prepaid_orders+s.cod_orders>s.orders_received)throw Error('Payment split exceeds orders received');

 const items=s.low_stock_items.map(p=>{
  if(typeof p.sku!=='string'||typeof p.name!=='string'||!Number.isSafeInteger(p.stock)||p.stock<0)
   throw Error('Invalid stock item');
  return '  '+clean(p.sku)+' — '+clean(p.name)+': '+p.stock;
 });

 return [
 'NEW PRATAP TOOL & ABRASIVE — Daily business summary',
 'Trading day: '+s.sales_day+' (IST)'+(s.generated_at_ist?'   generated '+s.generated_at_ist:''),
 '',
 'SALES',
 '  Orders received: '+s.orders_received+'   confirmed '+s.confirmed_orders+'   cancelled '+s.cancelled_orders,
 '  Order value: '+rupees(s.total_sales_paise)+'   (excludes cancelled orders)',
 '  Prepaid: '+s.prepaid_orders+' orders, '+rupees(s.prepaid_value_paise),
 '  COD: '+s.cod_orders+' orders, '+rupees(s.cod_value_paise),
 '  Discounts given: '+rupees(s.discount_paise),
 '  GST on the above: '+rupees(s.gst_collected_paise),
 '',
 'MONEY',
 '  Online payments received: '+rupees(s.online_received_paise)+'   (verified captures only)',
 '  COD collected: '+rupees(s.cod_collected_paise),
 '  COD awaiting collection: '+rupees(s.cod_pending_paise)+'   NOT received — do not count as cash',
 '  Refunds processed: '+rupees(s.refunded_paise),
 '  Gateway charges: '+rupees(s.gateway_fee_paise)+'   (estimated, as reported by the provider)',
 '',
 'OPERATIONS',
 '  Awaiting packing: '+s.awaiting_packing,
 '  Packed today: '+s.packed_today+'   dispatched '+s.dispatched_today+'   delivered '+s.delivered_today,
 '  Shipment exceptions: '+s.shipment_exceptions,
 '  Needing attention in the admin: '+s.needs_attention,
 '',
 'STOCK',
 '  Active products: '+s.active_products+'   units sold today: '+s.units_sold,
 '  Out of stock: '+s.out_of_stock+'   low stock: '+s.low_stock,
 ...(items.length?['  Lowest stock:',...items]:[]),
 '',
 'The attached CSV lists every active product with opening, sold, received and closing stock.',
 'Gross profit is not shown: purchase cost is not part of this summary, and an estimate would mislead.',
 ].join('\n');
}
