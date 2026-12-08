export const deliveryColumns=['pincode','state_name','state_code','shipping_inr','cod_inr','cod_enabled'];
export type DeliveryPolicy={pincode:string;state_name:string;state_code:string;shipping_paise:number;cod_paise:number;cod_enabled:boolean};
// Simple CSV format: one record per line, no quoted commas. State names contain no commas.
export function parseDelivery(input:string):DeliveryPolicy[]{
 if(input.length>150000)throw Error('File exceeds 150 KB');
 const lines=input.replace(/^\uFEFF/,'').split(/\r?\n/).filter(x=>x.trim());
 if(lines.shift()?.split(',').map(x=>x.trim()).join(',')!==deliveryColumns.join(','))throw Error('Use the provided CSV header');
 if(lines.length<1||lines.length>500)throw Error('Import 1–500 pincodes per batch');
 const seen=new Set<string>();
 function paise(value:string){if(!/^\d{1,6}(\.\d{1,2})?$/.test(value))throw Error('Invalid INR fee');const [a,b='']=value.split('.');const n=Number(a)*100+Number(b.padEnd(2,'0'));if(n>10000000)throw Error('Fee exceeds limit');return n;}
 return lines.map((line,i)=>{try{const r=line.split(',').map(x=>x.trim());if(r.length!==6)throw Error('Expected six columns');const [pincode,state_name,state_code,shipping,cod,enabled]=r;if(!/^[1-9]\d{5}$/.test(pincode)||seen.has(pincode)||state_name.length<2||state_name.length>100||!/^[\p{L} .&()-]+$/u.test(state_name)||!/^\d{2}$/.test(state_code)||!['true','false'].includes(enabled))throw Error('Invalid or duplicate delivery policy');seen.add(pincode);return {pincode,state_name,state_code,shipping_paise:paise(shipping),cod_paise:paise(cod),cod_enabled:enabled==='true'};}catch(e){throw Error(`Row ${i+2}: ${e instanceof Error?e.message:'Invalid input'}`)}});
}
