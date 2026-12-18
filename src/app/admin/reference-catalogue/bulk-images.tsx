'use client';
import {useEffect,useMemo,useRef,useState} from 'react';
import {useRouter} from 'next/navigation';
import {useFormGuidance} from '../form-guidance';
import {matchReferenceImages,missingPhotographs,type ImageModel} from '../../../lib/reference-image-match';

/* Bulk photograph intake for the reference catalogue.

   This is the existing uploader, extended rather than replaced: same endpoint, same one-image-
   per-model rule, same refusal to publish anything automatically. What is new is folder
   drag-and-drop, a thumbnail per file, matching on model number as well as SKU, a per-file
   source override, and a standing queue of the models still without a photograph.

   Nothing here invents an image. A file that does not identify exactly one model is listed with
   the reason and skipped, because attaching an approximately-right photograph to a tool is worse
   than showing none. */

type Row={file:File;url:string};

/* A dropped folder arrives as directory entries; walk them so a whole brand folder can be
   dropped at once. Falls back to the plain file list when the browser has no entry API. */
async function filesFromDrop(items:DataTransferItemList):Promise<File[]>{
 const entries:FileSystemEntry[]=[];
 for(const item of Array.from(items)){
  const entry=(item as DataTransferItem&{webkitGetAsEntry?:()=>FileSystemEntry|null}).webkitGetAsEntry?.();
  if(entry)entries.push(entry);
 }
 if(!entries.length)return [];
 const out:File[]=[];
 const readDir=(dir:FileSystemDirectoryEntry)=>new Promise<FileSystemEntry[]>(resolve=>{
  const reader=dir.createReader();const all:FileSystemEntry[]=[];
  const next=()=>reader.readEntries(batch=>{if(!batch.length)return resolve(all);all.push(...batch);next()},()=>resolve(all));
  next();
 });
 const walk=async(entry:FileSystemEntry,depth:number):Promise<void>=>{
  if(depth>4||out.length>=400)return;
  if(entry.isFile){
   const file=await new Promise<File|null>(resolve=>
    (entry as FileSystemFileEntry).file(f=>resolve(f),()=>resolve(null)));
   if(file)out.push(file);
   return;
  }
  for(const child of await readDir(entry as FileSystemDirectoryEntry))await walk(child,depth+1);
 };
 for(const entry of entries)await walk(entry,0);
 return out;
}

export default function BulkImages({models}:{models:ImageModel[]}){
 const router=useRouter();
 const stop=useRef(false);
 const show=useFormGuidance();
 const dropZone=useRef<HTMLDivElement>(null);
 const fileInput=useRef<HTMLInputElement>(null);
 const sourceInput=useRef<HTMLInputElement>(null);
 const confirmInput=useRef<HTMLInputElement>(null);
 const [rows,setRows]=useState<Row[]>([]);
 const [source,setSource]=useState('');
 const [perFileSource,setPerFileSource]=useState<Record<number,string>>({});
 const [confirmed,setConfirmed]=useState(false);
 const [busy,setBusy]=useState(false);
 const [dragging,setDragging]=useState(false);
 const [results,setResults]=useState<Record<number,string>>({});

 const files=useMemo(()=>rows.map(r=>r.file),[rows]);
 const matches=useMemo(()=>matchReferenceImages(files,models),[files,models]);
 const queue=useMemo(()=>missingPhotographs(models),[models]);
 const ready=matches.filter(m=>!m.error).length;
 const saved=Object.values(results).filter(v=>v==='Saved').length;

 // Object URLs are revoked when the selection changes, so a long session does not leak memory.
 useEffect(()=>()=>{rows.forEach(r=>URL.revokeObjectURL(r.url))},[rows]);

 const accept=(incoming:File[])=>{
  const images=incoming.filter(f=>/\.(jpe?g|png|webp)$/i.test(f.name)).slice(0,400);
  setRows(old=>{old.forEach(r=>URL.revokeObjectURL(r.url));
   return images.map(file=>({file,url:URL.createObjectURL(file)}))});
  setResults({});setPerFileSource({});setConfirmed(false);
 };

 async function upload(){
  if(busy)return;
  if(!rows.length||!ready){
   show({message:rows.length
    ?'No selected photographs match an eligible model. Rename each file to its proposed SKU or model number and choose the verified files again.'
    :'Choose or drop the exact-model photographs to upload.',target:dropZone.current??fileInput.current});
   return;
  }
  if(!source.trim()&&matches.some((m,i)=>!m.error&&!perFileSource[i]?.trim())){
   show({message:'Enter the source or image usage permission for this batch, or give every photograph its own source.',target:sourceInput.current});
   return;
  }
  if(!confirmed){
   show({message:'Review each matched model and tick the photograph permission confirmation before uploading.',target:confirmInput.current});
   return;
  }
  setBusy(true);stop.current=false;
  try{
   for(let i=0;i<matches.length;i++){
    const row=matches[i];
    if(stop.current)break;
    if(row.error||!row.model||results[i]==='Saved')continue;
    setResults(old=>({...old,[i]:'Uploading'}));
    try{
     const form=new FormData();
     form.set('id',row.model.id);
     form.set('image',row.file);
     form.set('source',(perFileSource[i]?.trim()||source.trim()));
     form.set('confirm','yes');
     form.set('only_missing','yes');
     const res=await fetch('/api/admin/reference-photo',
      {method:'POST',body:form,headers:{Accept:'application/json'},redirect:'error'});
     const data=await res.json();
     setResults(old=>({...old,[i]:res.ok&&data.status==='uploaded'?'Saved':'Rejected — review or retry'}));
    }catch{
     setResults(old=>({...old,[i]:'Uncertain — refresh before retry'}));
    }
   }
  }finally{setBusy(false);router.refresh()}
 }

 return <section className="admin-panel">
  <details>
   <summary><strong>Bulk upload verified product photographs</strong></summary>

   <div className="admin-photo-progress" role="status">
    <strong>{queue.withImage} of {queue.total} models have an approved photograph.</strong>
    {queue.missing.length>0&&<> {queue.missing.length} still missing.</>}
    <span className="admin-photo-bar" aria-hidden="true">
     <span style={{width:`${queue.total?Math.round(queue.withImage/queue.total*100):0}%`}}/>
    </span>
   </div>

   <p>Name each file exactly as its proposed SKU (<code>PT-BOSCH-BH426.jpg</code>). Matching is by
    SKU only — a model number alone is never enough to attach a photograph, because variants
    share model numbers. Where the intended model is obvious, the row suggests the filename to
    rename to. Only models with no image are eligible, and no image is published automatically.</p>

   <div ref={dropZone} className="admin-dropzone" data-dragging={dragging}
    onDragOver={e=>{e.preventDefault();setDragging(true)}}
    onDragLeave={()=>setDragging(false)}
    onDrop={async e=>{
     e.preventDefault();setDragging(false);
     if(busy)return;
     const dropped=await filesFromDrop(e.dataTransfer.items);
     accept(dropped.length?dropped:Array.from(e.dataTransfer.files));
    }}>
    <p><strong>Drop a folder of photographs here</strong>, or choose files below. Sub-folders are read too.</p>
    <label>Photographs (JPEG, PNG or WebP; maximum 4 MiB each)
     <input ref={fileInput} type="file" multiple accept="image/jpeg,image/png,image/webp" disabled={busy}
      onChange={e=>accept(Array.from(e.target.files??[]))}/>
    </label>
   </div>

   <label>Shared source / usage permission for this batch
    <input ref={sourceInput} value={source} maxLength={500} disabled={busy}
     onChange={e=>{setSource(e.target.value);setConfirmed(false)}}
     placeholder="Client photo collection, or the written licence reference for this source"/>
   </label>
   <label>
    <input ref={confirmInput} type="checkbox" checked={confirmed} disabled={busy}
     onChange={e=>setConfirmed(e.target.checked)}/> I verified every matched model and have
    permission to use these photographs.
   </label>

   <p role="status">{rows.length} files · {ready} eligible · {saved} saved this batch</p>

   {rows.length>0&&<div className="admin-photo-grid">
    {matches.map((m,i)=><figure key={i} data-state={m.error?'blocked':results[i]==='Saved'?'saved':'ready'}>
     <img src={rows[i].url} alt="" loading="lazy"/>
     <figcaption>
      <strong title={m.file.name}>{m.file.name}</strong>
      <span>{m.model?`${m.model.brand} ${m.model.model}`:'No match'}
</span>
      {m.suggestion&&<span className="admin-photo-hint">{m.suggestion}</span>}
      <span className="admin-photo-state">{results[i]??m.error??'Ready'}</span>
      {!m.error&&<input className="admin-photo-source" value={perFileSource[i]??''} disabled={busy}
        maxLength={500} placeholder="Source for this photograph (optional)"
        onChange={e=>setPerFileSource(old=>({...old,[i]:e.target.value}))}/>}
     </figcaption>
    </figure>)}
   </div>}

   <div className="admin-inline">
    <button type="button" disabled={busy} onClick={upload}>{busy?'Uploading…':'Upload matched photographs'}</button>
    {busy&&<button type="button" onClick={()=>{stop.current=true}}>Stop after current upload</button>}
   </div>

   {queue.missing.length>0&&<details className="admin-subpanel">
    <summary>Missing photograph queue — {queue.missing.length} models</summary>
    <p>Counted from the catalogue itself. Work through it brand by brand; each model needs one
     photograph of that exact model, with a recorded source.</p>
    <ul className="admin-photo-brands">
     {queue.byBrand.map(([brand,n])=><li key={brand}><strong>{brand}</strong> {n}</li>)}
    </ul>
    <div className="catalogue-scroll-window">
     <table><thead><tr><th>Brand</th><th>Model</th><th>Expected filename</th></tr></thead>
      <tbody>{queue.missing.map(m=><tr key={m.id}>
       <td>{m.brand}</td><td>{m.model}</td><td><code>{m.proposed_sku}.jpg</code></td></tr>)}
      </tbody></table>
    </div>
   </details>}
  </details>
 </section>;
}
