'use client';
import {useEffect,useState} from 'react';

/* A short, restrained celebration on a confirmed order: the crest settles and a few brand-coloured
   sparks fall once. It runs a single time, never loops, and does not render at all for a visitor
   who prefers reduced motion. */
export default function PaymentCelebration(){
 const [play,setPlay]=useState(false);
 useEffect(()=>{
  if(window.matchMedia('(prefers-reduced-motion: reduce)').matches)return;
  setPlay(true);
  const t=setTimeout(()=>setPlay(false),2600);
  return ()=>clearTimeout(t);
 },[]);
 if(!play)return null;
 return <div className="pt-celebrate" aria-hidden="true">
  {Array.from({length:14},(_,i)=><i key={i} style={{left:`${(i*7+4)%97}%`,animationDelay:`${(i%7)*0.12}s`}}/>)}
 </div>;
}
