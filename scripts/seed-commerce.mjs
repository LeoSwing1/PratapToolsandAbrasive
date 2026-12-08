import {readFileSync,existsSync} from 'node:fs';
import {resolve} from 'node:path';
import {createHash} from 'node:crypto';
import {parseCatalogue} from '../src/lib/catalogue-import.ts';
import {parseDelivery} from '../src/lib/delivery-import.ts';
const text=(v,min,max,pattern)=>typeof v==='string'&&v===v.trim()&&v.length>=min&&v.length<=max&&(!pattern||pattern.test(v));
const int=(v,min,max)=>Number.isSafeInteger(v)&&v>=min&&v<=max;
const number=(v,min,max)=>typeof v==='number'&&Number.isFinite(v)&&v>=min&&v<=max;
const obj=v=>!!v&&typeof v==='object'&&!Array.isArray(v);
function keys(value,allowed){if(!obj(value)||Object.keys(value).some(k=>!allowed.includes(k)))throw Error('Unexpected configuration fields');}
export function parsePolicy(p){
 keys(p,['billing','storefront','publish_products','packages']);
 if(p.publish_products!==undefined&&typeof p.publish_products!=='boolean')throw Error('publish_products must be boolean');
 if(p.billing!==undefined){const b=p.billing;keys(b,['seller_name','seller_address','gstin','state_code','prefix','shipping_gst_bps','cod_gst_bps','shipping_sac','cod_sac']);if(!text(b.seller_name,1,200)||!text(b.seller_address,5,500)||!text(b.gstin,15,15,/^[0-9]{2}[A-Z0-9]{13}$/)||!text(b.state_code,2,2,/^\d{2}$/)||!b.gstin.startsWith(b.state_code)||!text(b.prefix,1,4,/^[A-Z0-9]{1,4}$/)||!int(b.shipping_gst_bps,0,10000)||!int(b.cod_gst_bps,0,10000)||!text(b.shipping_sac,4,8,/^\d+$/)||!text(b.cod_sac,4,8,/^\d+$/))throw Error('Billing policy requires actual approved seller, GST and fee classification fields');}
 if(p.storefront!==undefined){const s=p.storefront;keys(s,['headline','message','support_email','support_phone','business_address']);if(!Object.keys(s).length||Object.entries(s).some(([k,v])=>!text(v,0,k==='business_address'?500:200)))throw Error('Invalid storefront content');if(s.support_email&&!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(s.support_email))throw Error('Invalid support email');if(s.support_phone&&!/^\+?[\d ()-]{7,20}$/.test(s.support_phone))throw Error('Invalid support phone');}
 if(p.packages!==undefined){if(!Array.isArray(p.packages)||p.packages.length>500)throw Error('Invalid packages array');const seen=new Set();for(const r of p.packages){keys(r,['sku','quantity','weight','length','breadth','height','max_rate_paise','allowed_couriers']);if(!text(r.sku,1,100)||!int(r.quantity,1,100)||!number(r.weight,.01,100)||!['length','breadth','height'].every(k=>number(r[k],.01,300))||!int(r.max_rate_paise,1,10000000)||!Array.isArray(r.allowed_couriers)||r.allowed_couriers.length<1||r.allowed_couriers.length>30||new Set(r.allowed_couriers).size!==r.allowed_couriers.length||r.allowed_couriers.some(x=>!int(x,1,2147483647)))throw Error('Invalid measured package policy');const k=r.sku.toLowerCase()+':'+r.quantity;if(seen.has(k))throw Error('Duplicate package policy');seen.add(k);}}
 return p;
}
export function loadSeed(dir='seed-data'){
 const get=(name,limit)=>{const path=resolve(dir,name);if(!existsSync(path))return null;const raw=readFileSync(path,'utf8');if(Buffer.byteLength(raw)>limit)throw Error(name+' exceeds size limit');return raw;};
 const catalogue=get('catalogue.csv',300000), delivery=get('delivery.csv',150000), policy=get('commerce.json',150000);
 if(catalogue===null&&delivery===null&&policy===null)return null;
 const batch={products:catalogue===null?[]:parseCatalogue(catalogue),delivery:delivery===null?[]:parseDelivery(delivery),policy:policy===null?{}:parsePolicy(JSON.parse(policy))};
 if(!batch.products.length&&!batch.delivery.length&&!Object.keys(batch.policy).length)throw Error('Seed is empty');
 return {...batch,digest:createHash('sha256').update(JSON.stringify(batch)).digest('hex')};
}
// All writes use the existing transactional inventory and delivery RPCs. Never reset opening stock.
export async function seedCommerce(c,actor,batch){
 await c.query('BEGIN');try{
  await c.query("SET LOCAL search_path=public; SET LOCAL lock_timeout='15s'; SET LOCAL statement_timeout='120s'; SELECT pg_advisory_xact_lock(872013016)");
  await c.query('CREATE TABLE IF NOT EXISTS pratap_internal.seed_batches(digest text PRIMARY KEY, actor uuid NOT NULL, applied_at timestamptz NOT NULL DEFAULT now()); REVOKE ALL ON pratap_internal.seed_batches FROM PUBLIC,anon,authenticated');
  if(!(await c.query('SELECT 1 FROM public.admins a JOIN auth.users u ON u.id=a.user_id WHERE a.user_id=$1 AND u.email_confirmed_at IS NOT NULL',[actor])).rowCount)throw Error('Verified administrator required');
  if((await c.query('SELECT 1 FROM pratap_internal.seed_batches WHERE digest=$1',[batch.digest])).rowCount){await c.query('COMMIT');return {skipped:true};}
  const p=parsePolicy(batch.policy);
  if(batch.products.length)await c.query('SELECT public.import_catalogue_drafts($1::jsonb,$2::uuid)',[JSON.stringify(batch.products),actor]);
  if(batch.delivery.length)await c.query('SELECT public.import_delivery_policy($1::jsonb,$2::uuid)',[JSON.stringify(batch.delivery),actor]);
  if(p.billing){const b=p.billing;const old=(await c.query('SELECT * FROM public.billing_settings WHERE id FOR UPDATE')).rows[0];if(!old)throw Error('Billing settings missing');if(old.approved&&Object.keys(b).some(k=>old[k]!==b[k]))throw Error('Existing approved billing differs. Use authorized settings to change it.');await c.query('UPDATE public.billing_settings SET seller_name=$1,seller_address=$2,gstin=$3,state_code=$4,prefix=$5,shipping_gst_bps=$6,cod_gst_bps=$7,shipping_sac=$8,cod_sac=$9,approved=true,fee_policy_approved=true WHERE id',[b.seller_name,b.seller_address,b.gstin,b.state_code,b.prefix,b.shipping_gst_bps,b.cod_gst_bps,b.shipping_sac,b.cod_sac]);}
  if(p.storefront){const fields=Object.keys(p.storefront);await c.query('UPDATE public.storefront_content SET '+fields.map((k,i)=>k+'=$'+(i+1)).join(',')+' WHERE id',fields.map(k=>p.storefront[k]));}
  for(const r of p.packages??[]){const row=(await c.query('SELECT id FROM public.products WHERE lower(sku)=lower($1)',[r.sku])).rows;if(row.length!==1)throw Error('Unknown or ambiguous package SKU');await c.query('INSERT INTO public.fulfillment_rules(product_id,quantity,weight,length,breadth,height,max_rate_paise,allowed_couriers,approved_by,enabled) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,true)',[row[0].id,r.quantity,r.weight,r.length,r.breadth,r.height,r.max_rate_paise,r.allowed_couriers,actor]);}
  if(p.publish_products===true&&batch.products.length)await c.query('UPDATE public.products SET active=true WHERE sku=ANY($1::text[]) AND NOT active',[batch.products.map(x=>x.sku)]);
  await c.query('INSERT INTO public.automation_audit(actor,action) VALUES($1,$2)',[actor,'Approved terminal seed: '+batch.products.length+' products, '+batch.delivery.length+' delivery zones, '+(p.packages?.length??0)+' package policies']);
  await c.query('INSERT INTO pratap_internal.seed_batches(digest,actor) VALUES($1,$2)',[batch.digest,actor]);await c.query('COMMIT');return {skipped:false,products:batch.products.length,zones:batch.delivery.length,packages:p.packages?.length??0};
 }catch(e){await c.query('ROLLBACK').catch(()=>{});throw e;}
}
