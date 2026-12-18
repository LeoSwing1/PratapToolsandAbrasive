import {warrantyText} from './invoice-document-core.ts';
export function invoiceLines(i:any):string[]{
 const {seller,order,items,destination_code}=i.snapshot;const same=seller.state_code===destination_code;
 const money=(n:number)=>'INR '+(Number(n)/100).toFixed(2);
 const breakdown=(tax:number)=>same?'CGST '+money(Math.floor(tax/2))+' / SGST '+money(Math.ceil(tax/2)):'IGST '+money(tax);
 const fees=i.snapshot.fees??[];
 const feeTax=fees.reduce((a:number,f:any)=>a+Number(f.tax_paise),0);
 return ['TAX INVOICE',i.number,'Issued: '+new Date(i.issued_at).toLocaleString('en-IN',{timeZone:'Asia/Kolkata'})+' IST',seller.seller_name,seller.seller_address,'GSTIN: '+seller.gstin,'Place of supply (state code): '+destination_code,...(order.gst_recipient?['Place of supply state: '+order.gst_recipient.state]:[]),'Order: '+order.id,'Customer: '+order.customer_name,order.address+', '+order.city+', '+order.state+' '+order.pincode,
 ...(order.gst_recipient?['Registered recipient: '+order.gst_recipient.business_name,'Recipient GSTIN: '+order.gst_recipient.gstin,'Billing address: '+order.gst_recipient.address+', '+order.gst_recipient.city+', '+order.gst_recipient.state+' '+order.gst_recipient.pincode,'Ship to: '+order.address+', '+order.city+', '+order.state+' '+order.pincode]:[]),
 ...items.flatMap((x:any)=>[x.name+' | '+x.sku+' | HSN '+x.hsn,...(warrantyText(x.warranty_terms,x.quantity)?[warrantyText(x.warranty_terms,x.quantity)!]:[]),'Qty '+x.quantity+' | Unit '+money(x.unit_paise)+' | Taxable '+money(x.unit_paise*x.quantity-x.tax_paise),...(Number(x.original_unit_paise)>Number(x.unit_paise)?['Original unit '+money(x.original_unit_paise)+' | Discount '+money((x.original_unit_paise-x.unit_paise)*x.quantity)]:[]),'GST '+(x.gst_bps_snapshot/100)+'% | '+breakdown(Number(x.tax_paise))]),
 ...fees.flatMap((f:any)=>[(f.kind==='shipping'?'Delivery':'COD handling')+' | SAC '+f.sac+' | Gross '+money(f.gross_paise),'Taxable '+money(f.gross_paise-f.tax_paise)+' | GST '+(f.gst_bps/100)+'% | '+breakdown(Number(f.tax_paise))]),
 ...(Number(order.discount_paise)>0?['Coupon '+order.coupon_code+' | Discount already included: '+money(order.discount_paise)]:[]),'Total taxable value: '+money(Number(order.total_paise)-Number(order.tax_paise)-feeTax),'Total GST included: '+money(Number(order.tax_paise)+feeTax),'Total: '+money(order.total_paise),'Payment at issue: '+order.payment_method+' / '+order.payment_status,'','Thank you for shopping with NEW PRATAP TOOL & ABRASIVE. We appreciate your business and look forward to serving you again.'];
}
