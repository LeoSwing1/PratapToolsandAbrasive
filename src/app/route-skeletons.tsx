/* Branded loading states shown while a route streams in.

   Next renders the nearest loading.tsx during navigation, so these double as the page-transition
   effect: the shell appears immediately in the right shape and fills in. Every block is marked
   aria-hidden with aria-busy on the container, so a screen reader announces "loading" once
   instead of reading placeholder boxes. The shimmer is disabled under prefers-reduced-motion by
   the existing .pt-skeleton rule. */
export function RailSkeleton({cards=6,heading=true}:{cards?:number;heading?:boolean}){
 return <section className="pt-rail-skeleton">
  {heading&&<div className="pt-skeleton pt-skeleton-heading" aria-hidden="true"/>}
  <div className="pt-skeleton-row">
   {Array.from({length:cards},(_,i)=><div key={i} className="pt-skeleton pt-skeleton-card" aria-hidden="true"/>)}
  </div>
 </section>;
}

export function ListingSkeleton({title}:{title:string}){
 return <main className="pt-loading" aria-busy="true" aria-label={title}>
  <div className="pt-skeleton pt-skeleton-bar" aria-hidden="true"/>
  <div className="pt-skeleton-listing">
   <aside className="pt-skeleton-filters" aria-hidden="true">
    {Array.from({length:5},(_,i)=><div key={i} className="pt-skeleton pt-skeleton-filter"/>)}
   </aside>
   <div className="pt-skeleton-row pt-skeleton-grid">
    {Array.from({length:12},(_,i)=><div key={i} className="pt-skeleton pt-skeleton-card"/>)}
   </div>
  </div>
 </main>;
}

export function DetailSkeleton(){
 return <main className="pt-loading" aria-busy="true" aria-label="Loading product">
  <div className="pt-skeleton pt-skeleton-bar" aria-hidden="true"/>
  <div className="pt-skeleton-detail">
   <div className="pt-skeleton pt-skeleton-photo" aria-hidden="true"/>
   <div className="pt-skeleton-lines" aria-hidden="true">
    {[82,60,40,96,70,52].map((w,i)=><div key={i} className="pt-skeleton pt-skeleton-line" style={{width:w+'%'}}/>)}
   </div>
  </div>
  <RailSkeleton cards={6}/>
 </main>;
}

export function PanelSkeleton({title,rows=4}:{title:string;rows?:number}){
 return <main className="pt-loading" aria-busy="true" aria-label={title}>
  <div className="pt-skeleton pt-skeleton-bar" aria-hidden="true"/>
  <div className="pt-skeleton-panels">
   {Array.from({length:rows},(_,i)=><div key={i} className="pt-skeleton pt-skeleton-panel" aria-hidden="true"/>)}
  </div>
 </main>;
}
