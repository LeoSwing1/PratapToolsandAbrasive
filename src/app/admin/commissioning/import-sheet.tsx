'use client';
import {useRouter} from 'next/navigation';
import {useState,type FormEvent} from 'react';

type Result={error?:string;updated?:number;skipped?:number;unmatched?:number;issues?:{row:number;sku:string;message:string}[]};

export default function SheetImport(){
 const router=useRouter();
 const [result,setResult]=useState<Result>();
 const [busy,setBusy]=useState(false);
 async function submit(event:FormEvent<HTMLFormElement>){
  event.preventDefault();
  if(busy)return;
  const form=event.currentTarget;
  setResult(undefined);setBusy(true);
  try{
   const res=await fetch('/api/admin/commissioning-sheet',{method:'POST',body:new FormData(form)});
   if(res.status===403){setResult({error:'Sign in as the owner again.'});return;}
   const body=await res.json() as Result;
   setResult(body);
   if(res.ok){form.reset();router.refresh();}
  }catch{setResult({error:'Could not confirm the result. Refresh the draft list before trying again.'});}
  finally{setBusy(false)}
 }
 return <div>
  <form onSubmit={submit} method="post" action="/api/admin/commissioning-sheet" encType="multipart/form-data">
   <input type="file" name="sheet" accept=".csv,text/csv" required aria-label="Filled commissioning sheet"/>
   <button disabled={busy}>{busy?'Checking sheet…':'Import filled sheet'}</button>
  </form>
  {result&&<div role="status" className={result.error?'admin-warning':'admin-notice'}>
   {result.error??`Updated ${result.updated} drafts. Skipped ${result.skipped} unchanged rows. ${result.unmatched} unknown or already published SKUs.`}
   {!!result.issues?.length&&<ul style={{maxHeight:200,overflow:'auto'}}>{result.issues.map((i,n)=><li key={n}>Row {i.row} {i.sku} — {i.message}</li>)}</ul>}
  </div>}
 </div>
}
