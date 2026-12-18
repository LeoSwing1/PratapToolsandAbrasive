'use client';
import {useCallback,useEffect,useId,useRef,useState} from 'react';
import Link from 'next/link';
import Icon from './icons';
import type {Taxonomy} from '../lib/discovery-core';

/* Primary shop navigation.

   Desktop: one shared panel under the bar. Hovering a trigger swaps the panel content; a short
   open delay and a longer close delay stop it flickering when the pointer crosses a gap. Click
   works too, so it behaves on a touch laptop.

   Keyboard and screen readers: every trigger is a button with aria-expanded and aria-controls
   pointing at the one panel, which is the disclosure pattern. Left/Right move between triggers,
   Escape closes and returns focus. Nothing depends on hover.

   Content is whatever the catalogue actually holds. Most of this shop's categories have no
   sub-categories, so a fixed column-per-category layout left the panel mostly empty. Instead each
   panel fills with what exists — sub-categories if there are any, then real products from that
   category — and the panel is only as tall as that content. Counts, prices, images and logos all
   come from the published catalogue; nothing here is padded with invented entries. */

export type MenuProduct={id:string;name:string;price_paise:number;image?:string};
import {referenceCategory,type PublicReference} from '../lib/reference-discovery';
export type MenuCounts={
 references?: PublicReference[];
 categories:Record<string,number>;
 brands:Record<string,number>;
 featured?:Record<string,MenuProduct[]>;
 artwork?:Record<string,string>;
};

type Props={taxonomy:Taxonomy;counts?:MenuCounts;maxCategories?:number};

const OPEN_DELAY=90;
const CLOSE_DELAY=220;
const money=(n:number)=>new Intl.NumberFormat('en-IN',
 {style:'currency',currency:'INR',minimumFractionDigits:n%100?2:0,maximumFractionDigits:n%100?2:0}).format(n/100);

export default function MegaMenu({taxonomy,counts,maxCategories=6}:Props){
 const panelId=useId();
 const [openKey,setOpenKey]=useState<string|null>(null);
 const [pointerFine,setPointerFine]=useState(false);
 const bar=useRef<HTMLDivElement>(null);
 const openTimer=useRef<ReturnType<typeof setTimeout>|null>(null);
 const closeTimer=useRef<ReturnType<typeof setTimeout>|null>(null);

 const roots=taxonomy.categories.filter(c=>!c.parent_id);
 const shown=roots.slice(0,maxCategories);
 const overflow=roots.slice(maxCategories);
 const children=(id:string)=>taxonomy.categories.filter(c=>c.parent_id===id);
 const catCount=(id:string)=>counts?.categories[id]??0;
 const brandCount=(id:string)=>counts?.brands[id]??0;
 const featured=(id:string)=>counts?.featured?.[id]??[];
 const artwork=(name:string)=>counts?.artwork?.[name];

 useEffect(()=>{
  const q=window.matchMedia('(hover:hover) and (pointer:fine)');
  const apply=()=>setPointerFine(q.matches);
  apply();
  q.addEventListener('change',apply);
  return ()=>q.removeEventListener('change',apply);
 },[]);

 const clearTimers=useCallback(()=>{
  if(openTimer.current)clearTimeout(openTimer.current);
  if(closeTimer.current)clearTimeout(closeTimer.current);
  openTimer.current=null;closeTimer.current=null;
 },[]);
 useEffect(()=>clearTimers,[clearTimers]);

 const openNow=useCallback((key:string)=>{clearTimers();setOpenKey(key)},[clearTimers]);
 const hoverOpen=useCallback((key:string)=>{
  if(!pointerFine)return;
  clearTimers();
  if(openKey)setOpenKey(key);
  else openTimer.current=setTimeout(()=>setOpenKey(key),OPEN_DELAY);
 },[pointerFine,openKey,clearTimers]);
 const hoverClose=useCallback(()=>{
  if(!pointerFine)return;
  clearTimers();
  closeTimer.current=setTimeout(()=>setOpenKey(null),CLOSE_DELAY);
 },[pointerFine,clearTimers]);

 /* Focus is moved outside the state updater: doing it inside re-entered the trigger's focus
    handler and immediately reopened the panel that Escape had just closed. */
 const close=useCallback((refocus?:boolean)=>{
  clearTimers();
  const key=openKey;
  setOpenKey(null);
  if(refocus&&key)bar.current?.querySelector<HTMLButtonElement>(`[data-key="${key}"]`)?.focus();
 },[clearTimers,openKey]);

 useEffect(()=>{
  if(!openKey)return;
  const onKey=(e:KeyboardEvent)=>{if(e.key==='Escape'){e.stopPropagation();close(true)}};
  const onDown=(e:MouseEvent)=>{if(!bar.current?.parentElement?.contains(e.target as Node))close()};
  document.addEventListener('keydown',onKey,true);
  document.addEventListener('pointerdown',onDown);
  return ()=>{document.removeEventListener('keydown',onKey,true);document.removeEventListener('pointerdown',onDown)};
 },[openKey,close]);

 const onTriggerKey=(e:React.KeyboardEvent<HTMLButtonElement>,key:string)=>{
  const triggers=[...(bar.current?.querySelectorAll<HTMLButtonElement>('[data-key]')??[])];
  const i=triggers.findIndex(t=>t.dataset.key===key);
  if(e.key==='ArrowRight'||e.key==='ArrowLeft'){
   e.preventDefault();
   const next=triggers[(i+(e.key==='ArrowRight'?1:triggers.length-1))%triggers.length];
   next?.focus();
   if(openKey)setOpenKey(next?.dataset.key??null);
  }else if(e.key==='ArrowDown'||e.key===' '||e.key==='Enter'){
   e.preventDefault();
   openNow(key);
   requestAnimationFrame(()=>document.getElementById(panelId)?.querySelector<HTMLAnchorElement>('a')?.focus());
  }
 };

 const trigger=(key:string,label:React.ReactNode,className?:string)=>
  <button key={key} type="button" data-key={key} className={'ap-mega-trigger'+(className?' '+className:'')}
   aria-expanded={openKey===key} aria-controls={panelId} aria-haspopup="true"
   onClick={()=>openKey===key?close(true):openNow(key)}
   onMouseEnter={()=>hoverOpen(key)}
   onKeyDown={e=>onTriggerKey(e,key)}>
   {label}<Icon name="chevron" size={12} className="ap-caret"/>
  </button>;

 /* Up to four real products, shown only when the category actually has them. */
 const productStrip=(id:string,name:string)=>{
  const items=featured(id);
  if(!items.length)return null;
  return <section className="ap-mega-feature">
   <h4>Popular in {name}</h4>
   <div className="ap-mega-feature-row">
    {items.slice(0,4).map(p=><Link key={p.id} href={'/product/'+p.id} onClick={()=>close()}>
     <span className="ap-mega-shot">{p.image
      ?<img src={p.image} alt="" loading="lazy" referrerPolicy="no-referrer"/>
      :<Icon name="brand" size={20}/>}</span>
     <span className="ap-mega-feature-name">{p.name}</span>
     <span className="ap-mega-feature-price">{money(p.price_paise)}</span>
    </Link>)}
   </div>
  </section>;
 };

 const sideActions=(main:{href:string;label:string})=>
  <div className="ap-mega-aside">
   <Link className="ap-mega-all" href={main.href} onClick={()=>close()}>
    {main.label}<Icon name="arrow-right" size={14} strokeWidth={2.2}/>
   </Link>
  </div>;

 const categoryPanel=(id:string,name:string,slug:string)=>{
  const kids=children(id);
  const art=artwork(name);
  const models=catCount(id)===0 ? counts?.references?.filter(r=>referenceCategory(r,slug))??[] : [];
  return <div className="ap-mega-grid"
 data-lean={kids.length===0&&featured(id).length===0}>
   <div className="ap-mega-main">
    {kids.length>0&&<section className="ap-mega-subs">
     <h4>Sub-categories</h4>
     <div className="ap-mega-cols">
      {kids.map(k=><Link key={k.id} href={'/shop/category/'+k.slug} onClick={()=>close()}>
       <span>{k.name}</span>{catCount(k.id)>0&&<em>{catCount(k.id)}</em>}
      </Link>)}
     </div>
    </section>}
    {productStrip(id,name)}
    {models.length>0&&<section className="pt-model-menu">
     <h4>{name} · {models.length} {models.length===1?'model':'models'}</h4>
     <div>{models.slice(0,4).map(r=><Link key={r.id} href={r.productHref||'/reference-catalogue?'+new URLSearchParams({brand:r.brand,q:r.model})} onClick={()=>close()}>
      <strong>{r.brand} {r.model}</strong><span>{r.name}</span>
     </Link>)}</div>
    </section>}
    {!models.length&&kids.length===0&&featured(id).length===0&&
     <p className="ap-mega-note">
      {catCount(id)>0
       ?`${catCount(id)} ${catCount(id)===1?'product':'products'} listed in ${name}.`
       :`${name} are currently unavailable online.`}
     </p>}
   </div>
   <div className="ap-mega-rail">
    {art&&<Link className="ap-mega-art" href={'/shop/category/'+slug} onClick={()=>close()}>
     <img src={art} alt="" loading="lazy" referrerPolicy="no-referrer"/>
     <span>{name}</span>
    </Link>}
    {sideActions({href:'/shop/category/'+slug,
      label:models.length?'Browse '+name+' models':catCount(id)>0?`View all ${name} (${catCount(id)})`:`View all ${name}`})}
   </div>
  </div>;
 };

 const brandPanel=()=><div className="ap-mega-grid">
  <div className="ap-mega-main">
   <div className="ap-mega-brands" data-empty={taxonomy.brands.length===0}>
    {taxonomy.brands.length
     ?taxonomy.brands.map(b=><Link key={b.id} href={'/shop/brand/'+b.slug} onClick={()=>close()}>
        {b.logo_url
         ?<img src={b.logo_url} alt="" loading="lazy" referrerPolicy="no-referrer"/>
         :<span className="ap-mega-brand-mark" aria-hidden="true">{b.name.trim().charAt(0).toUpperCase()}</span>}
        <span>{b.name}</span>{brandCount(b.id)>0&&<em>{brandCount(b.id)}</em>}
       </Link>)
     :<p className="ap-mega-note">{taxonomy.unavailable?'Brand listings are temporarily unavailable.':'Brand pages open as soon as the first brand is approved.'}</p>}
   </div>
  </div>
  <div className="ap-mega-rail">
   {sideActions({href:'/shop',label:'All products'})}
  </div>
 </div>;

 const categoryTiles=(list:typeof roots)=><div className="ap-mega-tiles">
  {list.map(c=>{
   const kids=children(c.id);
   return <section key={c.id}>
    <Link className="ap-mega-cat-head" href={'/shop/category/'+c.slug} onClick={()=>close()}>
     {artwork(c.name)
      ?<img className="ap-mega-tile-art" src={artwork(c.name)} alt="" loading="lazy" referrerPolicy="no-referrer"/>
      :<span className="ap-mega-brand-mark" aria-hidden="true">{c.name.trim().charAt(0).toUpperCase()}</span>}
     <span>{c.name}</span>{catCount(c.id)>0&&<em>{catCount(c.id)}</em>}
    </Link>
    {kids.slice(0,5).map(k=>
     <Link key={k.id} href={'/shop/category/'+k.slug} onClick={()=>close()}>{k.name}</Link>)}
   </section>;
  })}
 </div>;

 const allPanel=()=><div className="ap-mega-grid">
  <div className="ap-mega-main">
   {roots.length
    ?categoryTiles(roots)
    :<p className="ap-mega-note">{taxonomy.unavailable?'Categories are temporarily unavailable.':'Categories appear here once they are approved in the admin.'}</p>}
  </div>
  <div className="ap-mega-rail">
   {sideActions({href:'/shop',label:'All products'})}
  </div>
 </div>;

 const active=openKey==='all'?allPanel()
  :openKey==='brands'?brandPanel()
  :openKey==='more'
   ?<div className="ap-mega-grid"><div className="ap-mega-main">{categoryTiles(overflow)}</div>
     <div className="ap-mega-rail">{sideActions({href:'/shop',label:'All products'})}</div></div>
   :(()=>{const c=shown.find(x=>x.id===openKey);return c?categoryPanel(c.id,c.name,c.slug):null})();

 const label=openKey==='all'?'All categories'
  :openKey==='brands'?'Brands'
  :openKey==='more'?'More categories'
  :shown.find(c=>c.id===openKey)?.name??'';

 return <div className="ap-mega" onMouseLeave={hoverClose} onMouseEnter={clearTimers}>
  <div className="ap-mega-bar" ref={bar}>
   {trigger('all',<><Icon name="menu" size={15} strokeWidth={2.2}/> All Categories</>,'ap-mega-primary')}
   {shown.map(c=>trigger(c.id,c.name))}
   {overflow.length>0&&trigger('more',<>More</>)}
   {trigger('brands','Brands')}
   <Link className="ap-mega-link" href="/reference-catalogue">Model catalogue</Link>
   <Link className="ap-mega-link" href="/compare">Compare</Link>
   <Link className="ap-mega-link mk-nav-offers" href="/shop?offers=1"><Icon name="tag" size={13}/> Offers</Link>
  </div>
  <div id={panelId} className="ap-mega-panel" role="region" aria-label={label||'Shop navigation'}
   hidden={!openKey} onBlur={e=>{if(!e.currentTarget.contains(e.relatedTarget as Node))close()}}>
   <div className="ap-mega-panel-inner">{active}
    <div className="ap-mega-footer">
     <Link href="/combos" onClick={()=>close()}><Icon name="combo" size={14}/> Tool combos</Link>
     <Link href="/shop?offers=1" onClick={()=>close()}><Icon name="tag" size={14}/> Current offers</Link>
     <Link href="/reference-catalogue" onClick={()=>close()}><Icon name="brand" size={14}/> Browse by model</Link>
     <Link href="/enquire" onClick={()=>close()}><Icon name="headset" size={14}/> Bulk or trade enquiry</Link>
    </div>
   </div>
  </div>
 </div>;
}
