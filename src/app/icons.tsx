/* Approved storefront icon set. Line-art SVG only, no external icon dependency.
   Every glyph inherits currentColor so the approved red/navy palette applies. */
export type IconName=
 |'pin'|'gst'|'truck'|'headset'|'search'|'user'|'heart'|'cart'|'menu'|'chevron'|'tag'
 |'shield'|'verified'|'return'|'bolt'|'star'|'arrow'|'arrow-left'|'arrow-right'|'live'|'close'
 |'brand'|'delivery'|'invoice'|'support'|'check'|'plus'|'minus'|'combo';

const paths:Record<IconName,string>={
 pin:'M12 21s7-6.1 7-11a7 7 0 1 0-14 0c0 4.9 7 11 7 11z|M12 10.5a2.3 2.3 0 1 0 0-4.6 2.3 2.3 0 0 0 0 4.6z',
 gst:'M6 2.8h8.2L19 7.6V21H6z|M14 3v5h5|M9 12.5h6|M9 16h6',
 truck:'M3 6.8h10.5v8.4H3z|M13.5 10h3.6l2.9 3v2.2h-6.5z|M7.4 18.4a1.7 1.7 0 1 0 0-3.4 1.7 1.7 0 0 0 0 3.4z|M17.3 18.4a1.7 1.7 0 1 0 0-3.4 1.7 1.7 0 0 0 0 3.4z',
 headset:'M4 14.5v-2.8a8 8 0 1 1 16 0v2.8|M4 13.4h2.1a1 1 0 0 1 1 1v3.3a1 1 0 0 1-1 1H5.2A1.2 1.2 0 0 1 4 17.5z|M20 13.4h-2.1a1 1 0 0 0-1 1v3.3a1 1 0 0 0 1 1H19a1.2 1.2 0 0 0 1.2-1.2z',
 search:'M10.6 17.3a6.7 6.7 0 1 0 0-13.4 6.7 6.7 0 0 0 0 13.4z|M20.5 20.5 15.4 15.4',
 user:'M12 12.2a4.1 4.1 0 1 0 0-8.2 4.1 4.1 0 0 0 0 8.2z|M4.6 20.4c.6-3.9 3.7-6.2 7.4-6.2s6.8 2.3 7.4 6.2',
 heart:'M12 20.3 4.6 13a4.6 4.6 0 0 1 6.5-6.5l.9.9.9-.9A4.6 4.6 0 0 1 19.4 13z',
 cart:'M2.6 3.6h2.8l2.3 10.9h9.6l2.1-7.8H6.2|M9.6 20.2a1.5 1.5 0 1 0 0-3 1.5 1.5 0 0 0 0 3z|M16.8 20.2a1.5 1.5 0 1 0 0-3 1.5 1.5 0 0 0 0 3z',
 menu:'M3.6 6.6h16.8|M3.6 12h16.8|M3.6 17.4h16.8',
 chevron:'M6.5 9.4 12 14.8l5.5-5.4',
 tag:'M3.6 11.2V3.8h7.4l9.2 9.2-7.4 7.4z|M7.6 8.1a.9.9 0 1 0 0-1.8.9.9 0 0 0 0 1.8z',
 shield:'M12 2.9 4.8 5.8v6c0 4.3 3 7.6 7.2 9.3 4.2-1.7 7.2-5 7.2-9.3v-6z|M8.9 11.9l2.2 2.2 4-4.2',
 verified:'M12 2.6 14.3 5l3.3-.3.4 3.3 2.6 2.1-1.8 2.8 1 3.2-3.2 1-1.3 3-3.3-.9-3.3.9-1.3-3-3.2-1 1-3.2L3.4 10l2.6-2 .4-3.3L9.7 5z|M9.2 12.1l1.9 1.9 3.7-3.9',
 return:'M3.6 9.3h12.1a4.5 4.5 0 1 1 0 9H9.3|M7 5.6 3.4 9.3 7 13',
 bolt:'M13.4 2.8 5.2 13.6h5.6l-.9 7.6 8.3-10.9h-5.6z',
 star:'M12 3.4l2.7 5.5 6 .9-4.3 4.2 1 6-5.4-2.8-5.4 2.8 1-6-4.3-4.2 6-.9z',
 arrow:'M4.4 12h15.2|M13.6 5.8 19.8 12l-6.2 6.2',
 'arrow-left':'M14.6 6.2 8.8 12l5.8 5.8',
 'arrow-right':'M9.4 6.2 15.2 12l-5.8 5.8',
 live:'M12 14.1a2.1 2.1 0 1 0 0-4.2 2.1 2.1 0 0 0 0 4.2z|M8.2 8.2a5.4 5.4 0 0 0 0 7.6|M15.8 15.8a5.4 5.4 0 0 0 0-7.6|M5.4 5.4a9.3 9.3 0 0 0 0 13.2|M18.6 18.6a9.3 9.3 0 0 0 0-13.2',
 close:'M6.2 6.2 17.8 17.8|M17.8 6.2 6.2 17.8',
 brand:'M12 2.8 20 7v10l-8 4.2L4 17V7z|M12 12.1 20 7.4|M12 12.1 4 7.4|M12 12.1v9',
 delivery:'M3.4 7.2 12 3l8.6 4.2-8.6 4.3z|M3.4 7.2v9.6L12 21v-9.5|M20.6 7.2v9.6L12 21',
 invoice:'M5.4 2.9h13.2v18.2l-2.2-1.5-2.2 1.5-2.2-1.5-2.2 1.5-2.2-1.5-2.2 1.5z|M8.6 8h6.8|M8.6 12h6.8',
 support:'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18z|M9.4 9.6a2.7 2.7 0 1 1 3.4 2.9v1.6|M12 17.5h.02',
 check:'M4.8 12.6 9.6 17.4 19.2 7',
 plus:'M12 5.4v13.2|M5.4 12h13.2',
 minus:'M5.4 12h13.2',
 combo:'M3.2 8.4h8v8h-8z|M13 3.6h7.8v7.8H13z|M13.6 13.4h7v7h-7z'
};

export default function Icon({name,size=20,strokeWidth=1.6,className}:{name:IconName;size?:number;strokeWidth?:number;className?:string}){
 return <svg className={className} width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor"
  strokeWidth={strokeWidth} strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" focusable="false">
  {paths[name].split('|').map((d,i)=><path key={i} d={d}/>)}
 </svg>;
}

/* Solid star row used by the approved rating line. Half stars are rendered with a clip. */
export function Stars({value,size=11}:{value:number;size?:number}){
 const full=Math.round(Math.min(5,Math.max(0,value))*2)/2;
 return <span className="ap-stars" aria-hidden="true">{[0,1,2,3,4].map(i=>{
  const fill=full-i>=1?1:full-i>=.5?.5:0;
  return <svg key={i} width={size} height={size} viewBox="0 0 24 24" aria-hidden="true">
   <defs><linearGradient id={`ap-star-${i}-${fill}`}><stop offset={`${fill*100}%`} stopColor="currentColor"/><stop offset={`${fill*100}%`} stopColor="transparent"/></linearGradient></defs>
   <path d={paths.star} fill={fill?`url(#ap-star-${i}-${fill})`:'transparent'} stroke="currentColor" strokeWidth="1.5" strokeLinejoin="round"/>
  </svg>;
 })}</span>;
}
