export type Brand={id:string;name:string;slug:string;logo_url:string;active:boolean;display_order:number};
export type Category={id:string;name:string;slug:string;parent_id:string|null;active:boolean;display_order:number};
export type Taxonomy={unavailable?:boolean;brands:Brand[];categories:Category[]};
export const emptyTaxonomy:Taxonomy={brands:[],categories:[]};
export function visibleTaxonomy(brands:Brand[],categories:Category[]):Taxonomy{const roots=new Set(categories.filter(c=>c.active&&!c.parent_id).map(c=>c.id));return {brands:brands.filter(b=>b.active),categories:categories.filter(c=>c.active&&(!c.parent_id||roots.has(c.parent_id)))};}
export function categoryIds(t:Taxonomy,slug:string){const c=t.categories.find(c=>c.slug===slug);return c?[c.id,...t.categories.filter(x=>x.parent_id===c.id).map(x=>x.id)]:[];}
export type DiscoveryProduct={brand_id?:string|null;category_id?:string|null;price_paise:number;specifications?:{label:string;value:string}[]};
export function discoveryMatch(p:DiscoveryProduct,t:Taxonomy,f:{brand:string;category:string;minimum:string;maximum:string;specs:Record<string,string>}){if(f.brand&&!t.brands.some(b=>b.slug===f.brand&&b.id===p.brand_id))return false;if(f.category&&!categoryIds(t,f.category).includes(p.category_id??''))return false;if(f.minimum!==''&&p.price_paise<Number(f.minimum)*100)return false;if(f.maximum!==''&&p.price_paise>Number(f.maximum)*100)return false;return Object.entries(f.specs).every(([label,value])=>!value||p.specifications?.some(s=>s.label===label&&s.value===value));}
export const reviewStages=['catalogue_reference','awaiting_selection','client_selected','awaiting_pricing','awaiting_inventory','awaiting_tax_shipping','ready_for_approval','published','archived'] as const;
export const stageLabel=(s:string)=>s.replaceAll('_',' ').replace(/^./,v=>v.toUpperCase());
export function inrPaise(s:string){if(!/^\d{1,7}(\.\d{1,2})?$/.test(s))throw Error('Enter a nonnegative INR amount with at most two decimals');const [whole,frac='']=s.split('.');const n=Number(whole)*100+Number(frac.padEnd(2,'0'));if(n>100000000)throw Error('Amount exceeds supported limit');return n;}
export function priceMetrics(gross:number,gstBps:number,purchase:number,expenses:number){const net=Math.round(gross*10000/(10000+gstBps));return {net,margin:net-purchase,contribution:net-purchase-expenses};}

// Confirmed handover brands are public navigation metadata, not inventory claims. Other brands need a published SKU.
export const confirmedCatalogueBrands=['bosch','makita','eastman','turtle','eibenstock','endico','stellar'] as const;
export function publicBrandTaxonomy(t:Taxonomy,publishedBrandIds:readonly string[]):Taxonomy{const approved=new Set<string>(confirmedCatalogueBrands),listed=new Set(publishedBrandIds);return {...t,brands:t.brands.filter(b=>b.active&&(approved.has(b.slug)||listed.has(b.id)))};}
