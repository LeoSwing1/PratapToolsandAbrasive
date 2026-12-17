// Normalized evidence from an actual Shiprocket COD Remittance report, not inferred from delivery.
export type RemittanceRow={awb:string;utr:string;recorded_on:string;amount_paise:number};
export function parseRemittances(input:string):RemittanceRow[]{
 if(input.length>300000)throw Error('Remittance file exceeds 300 KB');
 const lines=input.replace(/^\uFEFF/,'').trim().split(/\r?\n/);
 if(lines.shift()!=='awb,utr,remitted_on,amount_inr'||!lines.length||lines.length>500)throw Error('Use normalized CSV header and 1–500 rows');
 const seen=new Set<string>();return lines.map((line,index)=>{
  const [awb,utr,day,amount,...extra]=line.split(',').map(v=>v.trim());
  if(extra.length||!/^[-A-Za-z0-9]{3,50}$/.test(awb??'')||!/^[-A-Za-z0-9]{3,80}$/.test(utr??'')||!/^\d{4}-\d{2}-\d{2}$/.test(day??'')||!/^\d{1,9}(\.\d{1,2})?$/.test(amount??''))throw Error('Invalid remittance row '+(index+2));
  const date=new Date(day+'T00:00:00Z');if(!Number.isFinite(date.valueOf())||date.toISOString().slice(0,10)!==day)throw Error('Invalid remittance date');
  const [whole,frac='']=amount.split('.'),amount_paise=Number(whole)*100+Number(frac.padEnd(2,'0')),key=awb+':'+utr;
  if(!amount_paise||seen.has(key))throw Error('Zero amount or duplicate AWB/UTR');seen.add(key);return {awb,utr,recorded_on:day,amount_paise};
 });
}
