export function chooseCourier(raw: any,allowed:number[],maxPaise:number,cod:boolean){
 const rows=raw?.data?.available_courier_companies;if(!Array.isArray(rows))throw Error('Serviceability response missing');
 const eligible=rows.flatMap((x:any)=>{const id=x?.courier_company_id;if(!Number.isSafeInteger(id)||!allowed.includes(id)||cod&&x.cod!==1)return [];if(typeof x.rate!=='number'||!Number.isFinite(x.rate)||x.rate<0)return [];const rate=Math.round(x.rate*100);if(!Number.isSafeInteger(rate)||rate>maxPaise)return [];return [{id,rate}]});
 return eligible.sort((a:{id:number;rate:number},b:{id:number;rate:number})=>a.rate-b.rate||a.id-b.id)[0]??null;
}
