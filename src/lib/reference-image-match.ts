export type ImageModel={id:string;proposed_sku:string;brand:string;model:string;image_path:string|null};
export function matchReferenceImages<T extends {name:string;size:number;type:string}>(files:T[],models:ImageModel[]){
 const index=new Map<string,ImageModel[]>();
 for(const model of models){const key=model.proposed_sku.trim().toUpperCase();index.set(key,[...(index.get(key)??[]),model]);}
 const matches=files.map(file=>{const key=file.name.replace(/\.(jpe?g|png|webp)$/i,'').trim().toUpperCase();const candidates=index.get(key)??[];const model=candidates.length===1?candidates[0]:null;const error=!/\.(jpe?g|png|webp)$/i.test(file.name)||!['image/jpeg','image/png','image/webp'].includes(file.type)||file.size<16||file.size>4*1024*1024?'Unsupported image or size (max 4 MiB)':candidates.length!==1?'No unique exact SKU match':model?.image_path?'Existing approved image; use individual replacement':null;return {file,model,error};});
 const counts=new Map<string,number>();for(const row of matches)if(row.model)counts.set(row.model.id,(counts.get(row.model.id)??0)+1);
 return matches.map(row=>({...row,error:row.error??(row.model&&counts.get(row.model.id)!>1?'Multiple files match this SKU':null)}));
}
