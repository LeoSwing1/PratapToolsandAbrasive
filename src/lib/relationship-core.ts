export type RelationshipKind='accessory'|'alternative';
export type ProductRelationship={related_id:string;kind:RelationshipKind};
export function eligibleRelationships<T extends {id:string;stock:number}>(products:readonly T[],rows:readonly ProductRelationship[],id:string,kind:RelationshipKind,limit=6):T[]{const available=new Map(products.filter(p=>p.id!==id&&p.stock>0).map(p=>[p.id,p]));return [...new Set(rows.filter(r=>r.kind===kind).map(r=>r.related_id))].flatMap(key=>{const p=available.get(key);return p?[p]:[]}).slice(0,limit)}
