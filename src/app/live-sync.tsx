'use client';
import {useEffect,useRef,useState} from 'react';
import {usePathname,useRouter} from 'next/navigation';
import {createBrowserClient} from '@supabase/ssr';
export type SyncScope='catalogue'|'admin'|'private';
// Only invalidation events are consumed. All business records are fetched through existing authorized server reads.
export function useLiveSync(scope:SyncScope,onChange:()=>void,enabled=true){
 const callback=useRef(onChange);callback.current=onChange;
 const [mode,setMode]=useState<'connecting'|'realtime'|'polling'>('connecting');
 useEffect(()=>{if(!enabled)return;let active=true;let realtime=false;let lastPoll=Date.now();let timer:ReturnType<typeof setTimeout>|undefined;let channel:ReturnType<ReturnType<typeof createBrowserClient>['channel']>|undefined;let client:ReturnType<typeof createBrowserClient>|undefined;
 const refresh=()=>{if(!active||document.visibilityState==='hidden')return;if(timer!==undefined)return;timer=setTimeout(()=>{timer=undefined;if(active&&document.visibilityState!=='hidden')callback.current()},350)};
 const url=process.env.NEXT_PUBLIC_SUPABASE_URL,key=process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY||process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
 if(url&&key){try{client=createBrowserClient(url,key);channel=client.channel('pt-sync-'+scope+'-'+Math.random().toString(36).slice(2)).on('postgres_changes',{event:'INSERT',schema:'public',table:scope==='admin'?'operation_signals':scope==='private'?'customer_sync_signals':'catalogue_signals'},refresh).subscribe(status=>{if(!active)return;realtime=status==='SUBSCRIBED';setMode(realtime?'realtime':'polling');if(realtime)refresh()});}catch{setMode('polling')}}else setMode('polling');
 const fallback=setInterval(()=>{const now=Date.now();if(!realtime||now-lastPoll>=60000){lastPoll=now;refresh();}},15000);window.addEventListener('focus',refresh);window.addEventListener('online',refresh);document.addEventListener('visibilitychange',refresh);
 return()=>{active=false;if(timer!==undefined)clearTimeout(timer);clearInterval(fallback);window.removeEventListener('focus',refresh);window.removeEventListener('online',refresh);document.removeEventListener('visibilitychange',refresh);if(channel&&client)void client.removeChannel(channel)};
 },[scope,enabled]);return mode;
}
export default function LiveRefresh({scope}:{scope:SyncScope}){const router=useRouter();useLiveSync(scope,()=>router.refresh());return null;}

export function RouteLiveRefresh(){const path=usePathname();const scope:SyncScope=(path.startsWith("/admin")||path.startsWith("/staff"))?"admin":path.startsWith("/account")||path.startsWith("/track")?"private":"catalogue";return <LiveRefresh scope={scope}/>;}
