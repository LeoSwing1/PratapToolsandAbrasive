'use client';
import {useEffect,useState} from 'react';

/* Cinematic welcome screen.

   Shown once per browser session on first arrival, then never again until the tab is closed —
   a module flag covers client-side navigation and sessionStorage covers a reload, so moving
   around the shop never replays it. It is skipped entirely when the owner has turned the splash
   off, when motion is off, and whenever the visitor prefers reduced motion.

   It hands over to the homepage by fading and scaling away rather than cutting, and it never
   blocks: the page behind is already rendered, Skip ends it immediately, and so does Escape or
   a click anywhere on it. */

let introShown=false;
const HOLD_MS=1900;
const FADE_MS=520;

export default function Splash({logo='',enabled=true}:{logo?:string;enabled?:boolean}){
 const [state,setState]=useState<'hidden'|'playing'|'leaving'>('hidden');

 useEffect(()=>{
  if(!enabled||!logo||introShown)return;
  if(window.matchMedia('(prefers-reduced-motion: reduce)').matches)return;
  try{if(sessionStorage.getItem('pt-intro-seen'))return}catch{/* private mode: fall through */}
  introShown=true;
  try{sessionStorage.setItem('pt-intro-seen','1')}catch{/* nothing to persist is fine */}
  setState('playing');
 },[logo,enabled]);

 /* The timers live in effects keyed on the phase. Scheduling them in the effect above meant a
    development double-invoke cleared the first run's timers while the guard stopped the second
    run from setting new ones, and the intro then never left. */
 useEffect(()=>{
  if(state!=='playing')return;
  const t=setTimeout(()=>setState('leaving'),HOLD_MS);
  return ()=>clearTimeout(t);
 },[state]);
 useEffect(()=>{
  if(state!=='leaving')return;
  const t=setTimeout(()=>setState('hidden'),FADE_MS);
  return ()=>clearTimeout(t);
 },[state]);

 // The intro covers the page, so it must never trap anyone: Escape always dismisses it.
 useEffect(()=>{
  if(state==='hidden')return;
  const onKey=(e:KeyboardEvent)=>{if(e.key==='Escape')setState('leaving')};
  document.addEventListener('keydown',onKey);
  return ()=>document.removeEventListener('keydown',onKey);
 },[state]);

 function dismiss(){setState('leaving')}

 if(state==='hidden')return null;
 return <div className="pt-intro-screen" data-state={state} role="presentation" onClick={dismiss}>
  <div className="pt-intro-lines" aria-hidden="true">
   {[0,1,2,3,4,5].map(n=><i key={n} className={'pt-powerline pt-powerline-'+n}/>)}
  </div>
  <div className="pt-intro-core">
   <span className="pt-intro-ring" aria-hidden="true"/>
   <span className="pt-intro-ring pt-intro-ring-2" aria-hidden="true"/>
   <img className="pt-intro-logo" src={logo} alt="" referrerPolicy="no-referrer"/>
   <strong className="pt-intro-word">NEW PRATAP TOOL &amp; ABRASIVE</strong>
   <span className="pt-intro-tag">Power tools · Abrasives · Hardware</span>
   <span className="pt-intro-bar" aria-hidden="true"><i/></span>
  </div>
  <button type="button" className="pt-intro-skip" onClick={e=>{e.stopPropagation();dismiss()}}>
   Skip intro →
  </button>
 </div>;
}
