import PurchaseEntry from '../entry-shell';
export const dynamic='force-dynamic';
export const metadata={title:'Continue purchase | NEW PRATAP TOOL & ABRASIVE'};
export default async function EditPurchase({params}:{params:Promise<{id:string}>}){
 const {id}=await params;
 return <PurchaseEntry purchaseId={id}/>;
}
