export type ImageModel={id:string;proposed_sku:string;brand:string;model:string;image_path:string|null};

const EXT=/\.(jpe?g|png|webp)$/i;
const MIME=['image/jpeg','image/png','image/webp'];
const MAX_BYTES=4*1024*1024;

/* A filename is matched to one model ONLY by its exact proposed SKU, compared case-insensitively.

   Matching on a bare model number was tried and deliberately rejected: a photograph named
   "BH426.jpg" can belong to any variant sharing that model number, and attaching an
   approximately-right photograph to a tool is worse than showing none. tests/bulk-reference-
   images.test.mjs pins this behaviour.

   To keep that safe rule usable, an unmatched file is given a *suggestion* instead: the SKU it
   most likely belongs to, by punctuation-insensitive SKU or by model number. A suggestion is
   text for the operator to act on by renaming the file. It never selects a model, and a file
   carrying one is still skipped by the uploader. */
const squash=(v:string)=>v.replace(/[^a-z0-9]+/gi,'').toUpperCase();
const baseName=(name:string)=>name.replace(/^.*[\\/]/,'').replace(EXT,'').trim();

export type ImageMatch<T>={file:T;model:ImageModel|null;error:string|null;suggestion:string|null};

export function matchReferenceImages<T extends {name:string;size:number;type:string}>(files:T[],models:ImageModel[]){
 const bySku=new Map<string,ImageModel[]>();
 const bySquashedSku=new Map<string,ImageModel[]>();
 const byModel=new Map<string,ImageModel[]>();
 const push=(m:Map<string,ImageModel[]>,k:string,v:ImageModel)=>{if(k)m.set(k,[...(m.get(k)??[]),v])};
 for(const model of models){
  push(bySku,model.proposed_sku.trim().toUpperCase(),model);
  push(bySquashedSku,squash(model.proposed_sku),model);
  push(byModel,squash(model.model),model);
 }

 const matches:ImageMatch<T>[]=files.map(file=>{
  const name=baseName(file.name);
  if(!EXT.test(file.name)||!MIME.includes(file.type)||file.size<16||file.size>MAX_BYTES)
   return {file,model:null,error:'Unsupported image or size (max 4 MiB)',suggestion:null};

  const exact=bySku.get(name.toUpperCase())??[];
  if(exact.length===1){
   const model=exact[0];
   return {file,model,
    error:model.image_path?'Existing approved image; use individual replacement':null,
    suggestion:null};
  }
  if(exact.length>1)
   return {file,model:null,error:'Several models share this SKU; resolve the duplicate first',suggestion:null};

  // No exact SKU. Offer a rename target only when one model is clearly indicated.
  const near=[bySquashedSku.get(squash(name))??[],byModel.get(squash(name))??[]].find(l=>l.length===1);
  return {file,model:null,error:'No exact SKU match',
   suggestion:near?`Rename to ${near[0].proposed_sku} if this is the ${near[0].brand} ${near[0].model}`:null};
 });

 // Two different files claiming the same model is also ambiguous; neither is uploaded.
 const counts=new Map<string,number>();
 for(const row of matches)if(row.model)counts.set(row.model.id,(counts.get(row.model.id)??0)+1);
 return matches.map(row=>({...row,
  error:row.error??(row.model&&counts.get(row.model.id)!>1?'Several files match this model':null)}));
}

/* The models still waiting for a photograph, so the queue is a fact about the catalogue rather
   than a number someone maintains by hand. */
export function missingPhotographs(models:ImageModel[]){
 const missing=models.filter(m=>!m.image_path);
 const byBrand=new Map<string,number>();
 for(const m of missing)byBrand.set(m.brand,(byBrand.get(m.brand)??0)+1);
 return {
  total:models.length,
  withImage:models.length-missing.length,
  missing,
  byBrand:[...byBrand.entries()].sort((a,b)=>b[1]-a[1]||a[0].localeCompare(b[0]))
 };
}
