export type CourierStrategy='cheapest'|'fastest'|'balanced';
export function chooseCourier(raw: any,allowed:number[],maxPaise:number,cod:boolean,strategy:CourierStrategy='cheapest',extraPaisePerDay=0){
 if(!['cheapest','fastest','balanced'].includes(strategy)||!Number.isSafeInteger(extraPaisePerDay)||extraPaisePerDay<0||extraPaisePerDay>100000)throw Error('Invalid courier policy');
 const rows=raw?.data?.available_courier_companies;if(!Array.isArray(rows)||raw.currency&&raw.currency!=='INR')throw Error('Serviceability response missing or wrong currency');
 const eligible=rows.flatMap((x:any)=>{const id=x?.courier_company_id;if(!Number.isSafeInteger(id)||!allowed.includes(id)||cod&&x.cod!==1||x.blocked===1||x.blocked==='1')return [];if(typeof x.rate!=='number'||!Number.isFinite(x.rate)||x.rate<0)return [];const rate=Math.round(x.rate*100);if(!Number.isSafeInteger(rate)||rate>maxPaise)return [];const v=String(x.estimated_delivery_days??'');const days=/^\d{1,3}$/.test(v)?Number(v):null;if(strategy!=='cheapest'&&days===null)return [];return [{id,rate,days}]});
 const score=(x:{rate:number;days:number|null})=>x.rate+(x.days??0)*extraPaisePerDay;
 const pick=eligible.sort((a:{id:number;rate:number;days:number|null},b:{id:number;rate:number;days:number|null})=>(strategy==='fastest'?(a.days??0)-(b.days??0):strategy==='balanced'?score(a)-score(b):0)||a.rate-b.rate||a.id-b.id)[0];return pick?{id:pick.id,rate:pick.rate}:null;
}
