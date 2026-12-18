import 'server-only';import {db} from './db';import {perRequest,shared,STOREFRONT_TAGS} from './cached';
export const fields='id,sku,name,description,price_paise,stock,category,gallery,created_at,reference_mrp_paise,subcategory,specifications,variant_group,variant_label,product_video_url,brand_id,category_id,model_number,owner_featured,specification_images,published_at';
import type {Content} from './storefront-types';
export const emptyContent:Content={headline:'',message:'',logo_url:'',support_email:'',support_phone:'',business_address:'',hero_video_url:'',hero_poster_url:''};
/* Branding, support details and hero media. The owner edits these rarely and every page needs
   them, so this is shared between requests and dropped by tag the moment the owner saves. The
   layout and the page both call it, so the per-request layer inside `shared` also collapses that
   duplicate into one query. */
async function readContent():Promise<Content>{try{const {data,error}=await db().from('storefront_content').select('headline,message,logo_url,support_email,support_phone,business_address,hero_video_url,hero_poster_url').eq('id',true).single();return error?emptyContent:{...emptyContent,...data}}catch{return emptyContent}}
export const content=shared(readContent,'storefront-content-read',{tags:[STOREFRONT_TAGS.content]});

/* The product list carries live stock and price. It is deduplicated WITHIN a render only, never
   shared between requests: a stale price or stock figure here would be shown to a customer as
   current, and could be checked out against. Several components on one page each asked for the
   catalogue, and this collapses those into a single read without ever serving an old figure. */
async function readCatalogue(){const all=[];for(let offset=0;offset<10000;offset+=200){const {data,error}=await db().from('products').select(fields).eq('active',true).order('name').order('id').range(offset,offset+199);if(error)throw error;all.push(...(data??[]));if(!data||data.length<200)return all;}throw Error('Catalogue exceeds supported capacity');}
export const catalogue=perRequest(readCatalogue);
