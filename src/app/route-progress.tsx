'use client';
import {useEffect,useRef,useState} from 'react';
import {usePathname,useSearchParams} from 'next/navigation';
import BrandLoader from './brand-loader';

/* Navigation feedback: a thin branded bar, and — when a route is genuinely slow — the branded
   loading panel.

   Both are driven by the real navigation lifecycle, not a timer: they start when a same-origin
   navigation is initiated (link click or history move) and end when the new pathname or query
   actually renders. The panel waits 380ms first, so quick navigations never flash it, and the
   previous page stays on screen until then instead of blanking.

   Under prefers-reduced-motion the creeping bar is skipped, but the panel is still shown — the
   feedback matters, the animation does not; the CSS holds its artwork still.

   The bar is pointer-events:none. The panel covers the viewport, so it is removed the moment the
   route resolves and it is never shown for a navigation that has already completed. */
const PANEL_DELAY_MS=380;

export default function RouteProgress(){
 const pathname=usePathname();
 const search=useSearchParams();
 const [value,setValue]=useState(0);
 const [panel,setPanel]=useState(false);
 const timer=useRef<ReturnType<typeof setInterval>|null>(null);
 const settle=useRef<ReturnType<typeof setTimeout>|null>(null);
 const hold=useRef<ReturnType<typeof setTimeout>|null>(null);
 const key=pathname+'?'+search.toString();
 const current=useRef(key);

 useEffect(()=>{
  if(typeof window==='undefined')return;
  const still=window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  const begin=()=>{
   if(!hold.current)hold.current=setTimeout(()=>setPanel(true),PANEL_DELAY_MS);
   if(still||timer.current)return;
   setValue(8);
   timer.current=setInterval(()=>setValue(v=>v<88?v+Math.max(1,(90-v)/12):v),110);
  };
  const onClick=(e:MouseEvent)=>{
   if(e.defaultPrevented||e.button!==0||e.metaKey||e.ctrlKey||e.shiftKey||e.altKey)return;
   const link=(e.target as Element|null)?.closest?.('a');
   if(!link)return;
   const href=link.getAttribute('href');
   if(!href||link.target==='_blank'||link.hasAttribute('download'))return;
   let url:URL;
   try{url=new URL(href,window.location.href)}catch{return}
   if(url.origin!==window.location.origin)return;
   if(url.pathname+url.search===window.location.pathname+window.location.search)return;
   begin();
  };
  document.addEventListener('click',onClick,true);
  window.addEventListener('popstate',begin);
  return ()=>{document.removeEventListener('click',onClick,true);window.removeEventListener('popstate',begin)};
 },[]);

 // The route actually changed: finish the bar, drop the panel.
 useEffect(()=>{
  if(current.current===key)return;
  current.current=key;
  if(timer.current){clearInterval(timer.current);timer.current=null}
  if(hold.current){clearTimeout(hold.current);hold.current=null}
  setPanel(false);
  setValue(100);
  if(settle.current)clearTimeout(settle.current);
  settle.current=setTimeout(()=>setValue(0),320);
 },[key]);

 useEffect(()=>()=>{
  if(timer.current)clearInterval(timer.current);
  if(settle.current)clearTimeout(settle.current);
  if(hold.current)clearTimeout(hold.current);
 },[]);

 if(!value&&!panel)return null;
 return <>
  {!!value&&<div className="pt-route-progress" aria-hidden="true"><span style={{width:value+'%',opacity:value===100?0.35:1}}/></div>}
  {panel&&<BrandLoader overlay label="Loading"/>}
 </>;
}
