export function creditTaxAllocation(originalGross:number,originalTax:number,priorGross:number,priorTax:number,priorCgst:number,gross:number,same:boolean){
 for(const n of [originalGross,originalTax,priorGross,priorTax,priorCgst,gross])if(!Number.isSafeInteger(n)||n<0)throw Error('Invalid credit amount');
 if(!originalGross||!gross||originalTax>originalGross||priorGross>originalGross-gross||priorTax>originalTax||priorCgst>priorTax)throw Error('Credit exceeds original invoice');
 const g=BigInt(originalGross),target=Number((2n*BigInt(originalTax)*BigInt(priorGross+gross)+g)/(2n*g));
 const tax=target-priorTax,cgst=same?Math.floor(target/2)-priorCgst:0;
 if(tax<0||tax>gross||cgst<0||cgst>tax)throw Error('Invalid cumulative tax allocation');
 return {tax,cgst,sgst:same?tax-cgst:0,igst:same?0:tax};
}
export function creditNoteLines(c:any){
 if(c.status!=='issued'||!c.number||!c.issued_at)throw Error('Credit note not issued');
 const s=c.snapshot,l=s.line,o=s.order,b=s.seller;const gross=Number(s.gross_paise),tax=Number(s.tax_paise);
 if(!Number.isSafeInteger(gross)||!Number.isSafeInteger(tax)||gross<=0||tax<0||tax>gross||gross!==Number(l.quantity)*Number(l.unit_paise))throw Error('Invalid credit note snapshot');
 const money=(n:number)=>'INR '+(n/100).toFixed(2);const same=b.state_code===s.destination_code;
 const cgst=s.cgst_paise===undefined?(same?Math.floor(tax/2):0):Number(s.cgst_paise),sgst=s.sgst_paise===undefined?(same?Math.ceil(tax/2):0):Number(s.sgst_paise),igst=s.igst_paise===undefined?(same?0:tax):Number(s.igst_paise);
 if([cgst,sgst,igst].some(x=>!Number.isSafeInteger(x)||x<0)||cgst+sgst+igst!==tax||(same?igst!==0:cgst+sgst!==0))throw Error('Invalid credit tax split');
 return ['GST CREDIT NOTE',c.number,'Issued: '+new Date(c.issued_at).toLocaleString('en-IN',{timeZone:'Asia/Kolkata'})+' IST','Original invoice: '+s.invoice_number,'Original invoice date: '+new Date(s.invoice_issued_at).toLocaleDateString('en-IN',{timeZone:'Asia/Kolkata'}),b.seller_name,b.seller_address,'Supplier GSTIN: '+b.gstin,'Recipient: '+o.customer_name,o.address+', '+o.city+', '+o.state+' '+o.pincode,'Place of supply: '+s.destination_code,'Reason: '+s.reason,'Order: '+c.order_id,'Product: '+l.name+' | '+l.sku+' | HSN '+l.hsn,'Quantity: '+l.quantity,...(s.original_quantity!==undefined?['Original invoice quantity: '+s.original_quantity]:[]),'Taxable credit: '+money(gross-tax),'GST rate: '+Number(l.gst_bps_snapshot)/100+'%',same?'CGST '+money(cgst)+' / SGST '+money(sgst):'IGST '+money(igst),'Total GST credit: '+money(tax),'Total credit: '+money(gross),'Refund reference: '+s.refund_reference,'Shipping and COD fees excluded.','Digitally generated; authorization on file.'];
}
