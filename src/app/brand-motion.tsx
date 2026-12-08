'use client';
import {useEffect,useRef,useState} from 'react';
import Aurora from './aurora';

// Film is optional editorial media, never product evidence or an ordering dependency.
export default function BrandMotion({video,poster}:{video?:string;poster?:string}){
 const ref=useRef<HTMLVideoElement>(null),host=useRef<HTMLDivElement>(null);
 const [paused,setPaused]=useState(false),[playing,setPlaying]=useState(false),[failed,setFailed]=useState(false);
 const [allowed,setAllowed]=useState(false);
 useEffect(()=>{const m=window.matchMedia('(prefers-reduced-motion: reduce)');const update=()=>setAllowed(!m.matches);update();m.addEventListener('change',update);return()=>m.removeEventListener('change',update)},[]);
 useEffect(()=>{const v=ref.current,el=host.current;if(!v||!el||!allowed||failed)return;let visible=false;let active=true;
 const sync=()=>{if(!active)return;if(visible&&!document.hidden&&!paused){void v.play().catch(()=>{if(active)setPlaying(false)})}else v.pause()};
 const obs=new IntersectionObserver(entries=>{visible=!!entries[0]?.isIntersecting;sync()},{threshold:.2});obs.observe(el);document.addEventListener('visibilitychange',sync);return()=>{active=false;obs.disconnect();document.removeEventListener('visibilitychange',sync);v.pause()};
 },[video,allowed,paused,failed]);
 return <><Aurora paused={paused}/>{video&&!failed&&allowed?<><div className={playing||poster||paused?"pt-brand-film":"pt-brand-film pt-film-awaiting"} ref={host}><video key={video} ref={ref} src={video} poster={poster||undefined} muted loop playsInline preload="none" onPlay={()=>setPlaying(true)} onPause={()=>setPlaying(false)} onError={()=>{setFailed(true);setPlaying(false)}} aria-hidden="true" tabIndex={-1}/></div></>:null}<button type="button" className="pt-motion-control" onClick={()=>setPaused(p=>!p)} aria-pressed={paused} aria-label={paused?'Resume ambient motion':'Pause ambient motion'}>{paused?'▶':'Ⅱ'} <span>{paused?'Play motion':'Pause motion'}</span>{video&&playing?<span className="pt-film-indicator" aria-hidden="true"/>:null}</button></>;
}
