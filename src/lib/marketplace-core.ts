export const optionalSections=['recommended','frequently-bought','recently-viewed','campaigns','support'] as const;
export type OptionalSection=typeof optionalSections[number];
export type MarketplaceSettings={motion:boolean;autoplay:boolean;splash:boolean;activity:boolean;arrivalDays:number;sections:OptionalSection[]};
export const defaultMarketplace:MarketplaceSettings={motion:true,autoplay:true,splash:true,activity:false,arrivalDays:30,sections:[...optionalSections]};
export function marketplaceSettings(value:unknown):MarketplaceSettings{const v=value&&typeof value==='object'?value as Record<string,unknown>:{};const sections=Array.isArray(v.sections)?[...new Set(v.sections.filter((x):x is OptionalSection=>typeof x==='string'&&optionalSections.includes(x as OptionalSection)))]:[...optionalSections];return {motion:typeof v.motion==='boolean'?v.motion:true,autoplay:typeof v.autoplay==='boolean'?v.autoplay:true,splash:typeof v.splash==='boolean'?v.splash:true,activity:v.activity===true,arrivalDays:Number.isInteger(v.arrivalDays)&&Number(v.arrivalDays)>=1&&Number(v.arrivalDays)<=180?Number(v.arrivalDays):30,sections};}
export type DiscoveryItem={id:string;brand_id?:string|null;category_id?:string|null;stock:number;price_paise:number;owner_featured?:boolean;published_at?:string|null};
export function publishedArrivals<T extends DiscoveryItem>(products:readonly T[],now:number,days:number,limit=6){return products.filter(p=>p.stock>0&&!!p.published_at&&Date.parse(p.published_at)<=now&&Date.parse(p.published_at)>=now-days*86400000).sort((a,b)=>Date.parse(b.published_at!)-Date.parse(a.published_at!)||a.id.localeCompare(b.id)).slice(0,limit);}
export function recommend<T extends DiscoveryItem>(products:readonly T[],seen:readonly string[],popular:readonly string[],limit=6):T[]{const anchors=products.filter(p=>seen.includes(p.id));const score=(p:T)=>anchors.reduce((s,a)=>s+(a.category_id&&a.category_id===p.category_id?6:0)+(a.brand_id&&a.brand_id===p.brand_id?3:0)+(Math.abs(a.price_paise-p.price_paise)<=Math.max(a.price_paise*.25,1000)?1:0),0)+(p.owner_featured?2:0)+(popular.includes(p.id)?3:0);return products.filter(p=>p.stock>0&&!seen.includes(p.id)&&score(p)>0).sort((a,b)=>score(b)-score(a)||a.id.localeCompare(b.id)).slice(0,limit);}
export function recentIds(raw:unknown):string[]{return Array.isArray(raw)?[...new Set(raw.filter((x):x is string=>typeof x==='string'&&/^[0-9a-f-]{36}$/i.test(x)))].slice(0,12):[];}
export type Activity={product_id:string;day:string};

export type PurchasePair={first:string;second:string;count:number};
export function coPurchased<T extends DiscoveryItem>(products:readonly T[],anchors:readonly string[],pairs:readonly PurchasePair[],limit=6):T[]{
 const a=new Set(anchors),scores=new Map<string,number>();
 for(const p of pairs){if(!Number.isSafeInteger(p.count)||p.count<3||p.first===p.second)continue;const target=a.has(p.first)?p.second:a.has(p.second)?p.first:null;if(target&&!a.has(target))scores.set(target,Math.max(scores.get(target)??0,p.count));}
 return products.filter(p=>p.stock>0&&scores.has(p.id)).sort((x,y)=>scores.get(y.id)!-scores.get(x.id)!||x.id.localeCompare(y.id)).slice(0,limit);
}
