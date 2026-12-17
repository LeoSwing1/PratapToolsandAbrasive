/** Published model references are discovery records, never sellable SKUs. */
export type PublicReference={id:string;brand:string;model:string;name:string;category:string;photo:string|null;productHref:string|null};
const norm=(v:string)=>v.toLowerCase().replace(/[^a-z0-9]+/g,' ').trim();
const compact=(v:string)=>norm(v).replace(/ /g,'');
export function referenceCategory(r:Pick<PublicReference,'name'|'category'>,slug:string){
 if(!slug)return true;
 const n=norm(r.name),c=norm(r.category);
 switch(slug){
  case 'drills':return /\b(drill\w*|driver\w*)\b/.test(n)&&c==='drilling and demolition';
  case 'hammers':return /\b(hammer\w*|breaker\w*|demolition)\b/.test(n)&&c==='drilling and demolition';
  case 'rotary-hammers':return /\brotary hammer\b/.test(n);
  case 'demolition-hammers':return /\b(demolition|breaker)\b/.test(n)&&c==='drilling and demolition';
  case 'grinders':return /\bgrind\w*\b/.test(n)||c==='grinding';
  case 'cutters':return c==='cutting'&&!/\bsaw\w*\b/.test(n);
  case 'saws':return /\bsaw\w*\b/.test(n);
  case 'woodworking-tools':return c==='woodworking';
  case 'welding-equipment':return c==='welding';
  case 'cleaning-equipment':return c==='cleaning';
  case 'automotive-tools':return c==='automotive';
  case 'painting-equipment':return c==='painting and heat tools';
  case 'accessories':return /\b(accessor\w*|abrasive\w*|disc\w*|blade\w*|bits?)\b/.test(n);
  case 'spare-parts':return /\b(spare|replacement|armature|carbon brush)\b/.test(n);
  default:return c===norm(slug);
 }
}
export function findReferences(rows:PublicReference[],f:{query?:string;brand?:string;category?:string;legacyCategory?:string;commercialOnly?:boolean}){
 if(f.commercialOnly)return [];
 const q=norm(f.query??''),words=q.split(' ').filter(Boolean);
 return rows.filter(r=>{
  if(f.brand&&compact(r.brand)!==compact(f.brand))return false;
  if(f.category&&!referenceCategory(r,f.category))return false;
  if(f.legacyCategory&&norm(r.category)!==norm(f.legacyCategory)&&!referenceCategory(r,norm(f.legacyCategory).replace(/ /g,'-')))return false;
  const hay=norm([r.brand,r.model,r.name,r.category].join(' '));
  return !q||words.every(w=>hay.includes(w))||compact(r.model)===compact(q)||compact(r.brand+' '+r.model)===compact(q);
 });
}
