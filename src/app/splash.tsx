'use client';
import {useEffect,useState} from 'react';

// CSS runs from first paint. Realtime updates do not remount the intro.
export default function Splash({logo,enabled}:{logo:string;enabled:boolean}){
 const [visible,setVisible]=useState(true);
 useEffect(()=>{
  if(!enabled)return;
  const motion=window.matchMedia('(prefers-reduced-motion: reduce)');
  const escape=(e:KeyboardEvent)=>{if(e.key==='Escape')setVisible(false)};
  const restore=(e:PageTransitionEvent)=>{if(e.persisted)setVisible(!motion.matches)};
  const cancel=()=>{if(motion.matches)setVisible(false)};
  cancel();
  document.addEventListener('keydown',escape);
  window.addEventListener('pageshow',restore);
  motion.addEventListener('change',cancel);
  return ()=>{
   document.removeEventListener('keydown',escape);
   window.removeEventListener('pageshow',restore);
   motion.removeEventListener('change',cancel);
  };
 },[enabled]);
 // Remove the node even if animationend fired before hydration.
 useEffect(()=>{
  if(!enabled||!visible)return;
  const timer=setTimeout(()=>setVisible(false),850);
  return ()=>clearTimeout(timer);
 },[enabled,visible]);
 const dismiss=()=>setVisible(false);
 if(!enabled||!visible||!logo)return null;
 return <div className="pt-intro-screen" role="presentation" onClick={dismiss}
  onAnimationEnd={e=>{if(e.target===e.currentTarget)dismiss()}}>
  <div className="pt-intro-lines" aria-hidden="true">
   {[0,1,2,3,4,5].map(n=><i key={n} className={'pt-powerline pt-powerline-'+n}/>)}
  </div>
  <div className="pt-intro-core">
   <span className="pt-intro-ring" aria-hidden="true"/>
   <span className="pt-intro-ring pt-intro-ring-2" aria-hidden="true"/>
   <img className="pt-intro-logo" src={logo} width={100} height={100} fetchPriority="high" alt="" referrerPolicy="no-referrer"/>
   <strong className="pt-intro-word">NEW PRATAP TOOL &amp; ABRASIVE</strong>
   <span className="pt-intro-tag">Power tools · Abrasives · Hardware</span>
   <span className="pt-intro-bar" aria-hidden="true"><i/></span>
  </div>
  <button type="button" className="pt-intro-skip" onClick={e=>{e.stopPropagation();dismiss()}}>
   Skip intro →
  </button>
 </div>;
}
