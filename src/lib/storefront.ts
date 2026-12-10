import 'server-only';import {db} from './db';
export const fields='id,sku,name,description,price_paise,stock,category,gallery,created_at,reference_mrp_paise,subcategory,specifications,variant_group,variant_label,product_video_url,brand_id,category_id,model_number,owner_featured,specification_images,published_at';
import type {Content} from './storefront-types';
export const emptyContent:Content={headline:'',message:'',logo_url:'',support_email:'',support_phone:'',business_address:'',hero_video_url:'',hero_poster_url:''};
export async function content():Promise<Content>{try{const {data,error}=await db().from('storefront_content').select('headline,message,logo_url,support_email,support_phone,business_address,hero_video_url,hero_poster_url').eq('id',true).single();return error?emptyContent:{...emptyContent,...data}}catch{return emptyContent}}

export async function catalogue(){const all=[];for(let offset=0;offset<10000;offset+=200){const {data,error}=await db().from('products').select(fields).eq('active',true).order('name').order('id').range(offset,offset+199);if(error)throw error;all.push(...(data??[]));if(!data||data.length<200)return all;}throw Error('Catalogue exceeds supported capacity');}
