'use client';
import {useEffect,useState} from 'react';
import {usePathname,useSearchParams} from 'next/navigation';

// Only the route's loading boundary can show a logo.
export default function RouteProgress(){
 const pathname=usePathname();
 const search=useSearchParams();
 const [pending,setPending]=useState(false);
 useEffect(()=>{
  setPending(false);
  if(window.matchMedia('(prefers-reduced-motion: reduce)').matches)return;
  let timer:ReturnType<typeof setTimeout>|undefined;
  const begin=(url:URL)=>{
   clearTimeout(timer);
   const show=url.pathname!=='/'&&url.pathname+url.search!==pathname+window.location.search;
   setPending(show);
   if(show)timer=setTimeout(()=>setPending(false),8000);
  };
  const onClick=(e:MouseEvent)=>{
   if(e.defaultPrevented||e.button!==0||e.metaKey||e.ctrlKey||e.shiftKey||e.altKey)return;
   const link=(e.target as Element|null)?.closest?.('a');
   if(!link||link.target==='_blank'||link.hasAttribute('download'))return;
   const url=new URL(link.href,location.href);
   if(url.origin!==window.location.origin)return;
   begin(url);
  };
  const onBack=()=>begin(new URL(location.href));
  document.addEventListener('click',onClick,true);
  window.addEventListener('popstate',onBack);
  return ()=>{
   clearTimeout(timer);
   document.removeEventListener('click',onClick,true);
   window.removeEventListener('popstate',onBack);
  };
 },[pathname,search]);
 return pending?<div className="pt-route-progress" aria-hidden="true"><span/></div>:null;
}
