'use client';
import {useEffect,useRef,useState} from 'react';
import {usePathname,useSearchParams} from 'next/navigation';

/* A thin branded bar across the top of the viewport while a route is changing.

   It starts when a same-origin navigation is initiated (link click or history move), creeps
   forward, then completes when the new pathname or query actually renders. Purely visual, in a
   fixed overlay with pointer-events:none, so it can never intercept a click. Hidden entirely
   under prefers-reduced-motion, where the route-level skeletons already give the feedback. */
export default function RouteProgress(){
 const pathname=usePathname();
 const search=useSearchParams();
 const [value,setValue]=useState(0);
 const timer=useRef<ReturnType<typeof setInterval>|null>(null);
 const settle=useRef<ReturnType<typeof setTimeout>|null>(null);
 const key=pathname+'?'+search.toString();
 const current=useRef(key);

 useEffect(()=>{
  if(typeof window==='undefined')return;
  if(window.matchMedia('(prefers-reduced-motion: reduce)').matches)return;

  const begin=()=>{
   if(timer.current)return;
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

 // The route actually changed: finish the bar, then clear it.
 useEffect(()=>{
  if(current.current===key)return;
  current.current=key;
  if(timer.current){clearInterval(timer.current);timer.current=null}
  setValue(100);
  if(settle.current)clearTimeout(settle.current);
  settle.current=setTimeout(()=>setValue(0),320);
 },[key]);

 useEffect(()=>()=>{
  if(timer.current)clearInterval(timer.current);
  if(settle.current)clearTimeout(settle.current);
 },[]);

 if(!value)return null;
 return <div className="pt-route-progress" aria-hidden="true">
  <span style={{width:value+'%',opacity:value===100?0.35:1}}/>
 </div>;
}
