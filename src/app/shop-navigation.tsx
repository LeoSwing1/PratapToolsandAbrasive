'use client';
import {useRef,useState} from 'react';
import Link from 'next/link';
import Icon from './icons';
import type {Taxonomy} from '../lib/discovery-core';
import type {MenuCounts} from './mega-menu';

/* Small-screen shop navigation: a full-height sheet with expandable sections.

   Everything stacks in a single column and wraps, so nothing can run off the right edge the way
   the old single-row brand list did. Each category expands in place instead of opening a second
   screen, and the parent category stays reachable as its own "All …" link. */

export default function ShopNavigation({taxonomy:t,counts}:{taxonomy:Taxonomy;counts?:MenuCounts}){
 const menu=useRef<HTMLDialogElement>(null);
 const [expanded,setExpanded]=useState<string|null>(null);
 const close=()=>{menu.current?.close();setExpanded(null)};
 const roots=t.categories.filter(c=>!c.parent_id);
 const children=(id:string)=>t.categories.filter(c=>c.parent_id===id);
 const catCount=(id:string)=>counts?.categories[id]??0;
 const brandCount=(id:string)=>counts?.brands[id]??0;

 return <>
  <button type="button" className="pt-menu-button" aria-label="Open shop navigation" aria-haspopup="dialog"
   onClick={()=>menu.current?.showModal()}>
   <Icon name="menu" size={23}/><span className="pt-menu-text">All Categories</span>
  </button>
  <dialog ref={menu} className="pt-shop-menu ap-sheet" aria-label="Shop by brand or category"
   onClose={()=>setExpanded(null)} onClick={e=>{if(e.target===e.currentTarget)close()}}>
   <div className="pt-shop-menu-body ap-sheet-body">
    <header>
     <h2>Browse the shop</h2>
     <button type="button" onClick={close} aria-label="Close navigation"><Icon name="close" size={18} strokeWidth={2.2}/></button>
    </header>

    <div className="ap-sheet-scroll">
    <Link className="ap-sheet-all" href="/shop" onClick={close}>
     All products <Icon name="arrow-right" size={14} strokeWidth={2.2}/>
    </Link>

    <section className="ap-sheet-section">
     <h3>Shop by category</h3>
     {roots.length?roots.map(c=>{
      const kids=children(c.id);
      const open=expanded===c.id;
      return <div className="ap-sheet-row" key={c.id}>
       <div className="ap-sheet-row-head">
        <Link href={'/shop/category/'+c.slug} onClick={close}>
         {c.name}{catCount(c.id)>0&&<em>{catCount(c.id)}</em>}
        </Link>
        {kids.length>0&&<button type="button" aria-expanded={open}
          aria-label={(open?'Collapse ':'Expand ')+c.name}
          onClick={()=>setExpanded(open?null:c.id)}>
          <Icon name="chevron" size={16} strokeWidth={2.2}/>
         </button>}
       </div>
       {open&&kids.length>0&&<div className="ap-sheet-children">
        <Link href={'/shop/category/'+c.slug} onClick={close}>All {c.name}</Link>
        {kids.map(k=><Link key={k.id} href={'/shop/category/'+k.slug} onClick={close}>
         {k.name}{catCount(k.id)>0&&<em>{catCount(k.id)}</em>}
        </Link>)}
       </div>}
      </div>;
     }):<p className="ap-mega-note">{t.unavailable?'Category listings are temporarily unavailable.':'Category listings are being approved.'}</p>}
    </section>

    <section className="ap-sheet-section">
     <h3>Shop by brand</h3>
     {t.brands.length
      ?<div className="ap-sheet-brands">{t.brands.map(b=>
         <Link key={b.id} href={'/shop/brand/'+b.slug} onClick={close}>
          {b.name}{brandCount(b.id)>0&&<em>{brandCount(b.id)}</em>}
         </Link>)}</div>
      :<p className="ap-mega-note">{t.unavailable?'Brand listings are temporarily unavailable.':'Brand listings are being approved.'}</p>}
    </section>
    </div>

    <div className="ap-sheet-footer">
     <Link href="/reference-catalogue" onClick={close}><Icon name="brand" size={15}/> Browse by model</Link>
     <Link href="/combos" onClick={close}><Icon name="combo" size={15}/> Tool combos</Link>
     <Link href="/track" onClick={close}><Icon name="truck" size={15}/> Track an order</Link>
     <Link href="/enquire" onClick={close}><Icon name="headset" size={15}/> Product, service or bulk enquiry</Link>
    </div>
   </div>
  </dialog>
 </>;
}
