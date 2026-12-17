import 'server-only';
import {db} from './db';
import {referenceShoppingLinks} from './reference-commerce';
import type {PublicReference} from './reference-discovery';
export type ReferenceResult={rows:PublicReference[];unavailable:boolean};
export async function publicReferences():Promise<ReferenceResult>{
 try{
  const {data,error}=await db().from('catalogue_references').select('id,candidate_key,brand,model,name,category,image_path').eq('visible',true).order('brand').order('model').limit(500);
  if(error)throw error;
  const rows=data??[];
  const links=await referenceShoppingLinks(rows);
  return {unavailable:false,rows:rows.map(r=>({id:r.id,brand:r.brand,model:r.model,name:r.name,category:r.category,photo:r.image_path?'/api/reference-photo/'+encodeURIComponent(r.id)+'?v='+encodeURIComponent(r.image_path):null,productHref:links.get(r.candidate_key)??null}))};
 }catch{return {rows:[],unavailable:true};}
}
