import Enquiry from './request';
export const metadata={title:'Tool, repair and bulk enquiries | NEW PRATAP TOOL & ABRASIVE'};
export default async function Enquire({searchParams}:{searchParams:Promise<{kind?:string;brand?:string;item?:string}>}){const p=await searchParams;return <Enquiry initialKind={typeof p.kind==='string'?p.kind:''} initialBrand={typeof p.brand==='string'?p.brand.slice(0,80):''} initialItem={typeof p.item==='string'?p.item.slice(0,120):''}/>}
