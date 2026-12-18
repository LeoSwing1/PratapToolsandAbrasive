'use client';
import {usePathname} from 'next/navigation';
import Link from 'next/link';
import {useEffect,useState,type ReactNode} from 'react';
import {ADMIN_SECTIONS,locate} from '../../lib/admin-sections-core';

/* Six sections. Dashboard, Products, Brands & categories, Orders, Reports, Settings — and
   nothing else in the sidebar. The screens of whichever section you are in appear as a tab row
   beside the content. src/lib/admin-sections-core.ts holds the mapping, with tests. */

export default function WorkspaceNavigation({children}:{children:ReactNode}){
 const path=usePathname();
 const [expanded,setExpanded]=useState(false);
 useEffect(()=>{setExpanded(false)},[path]);
 const {section,tab}=locate(path??'');
 const heading=tab?.name??section?.name??'Commerce workspace';
 return <div className="admin-sidebar admin-navigation">
  <div className="admin-nav-brand">
   <Link className="admin-brand pt-admin-logo" href="/admin">
    <img src="/branding/pratap-logo.jpg" alt="NEW PRATAP TOOL &amp; ABRASIVE admin workspace"/>
    <span className="pt-full-business-name">NEW PRATAP TOOL &amp; ABRASIVE</span>
   </Link>
   <button type="button" className="admin-nav-toggle" aria-controls="admin-nav-links" aria-expanded={expanded} onClick={()=>setExpanded(v=>!v)}>
    {expanded?'Close menu':'Menu ☰'}
   </button>
  </div>
  <p className="admin-nav-current">{section&&tab&&section.name!==tab.name?section.name+' · '+tab.name:heading}</p>
  <div id="admin-nav-links" className={expanded?'admin-nav-links expanded':'admin-nav-links'}>
   <nav aria-label="Admin sections" className="admin-nav-sections">
    {ADMIN_SECTIONS.map(s=>
     <Link href={s.href} key={s.href} aria-current={section?.name===s.name?'page':undefined}>{s.name}</Link>)}
   </nav>
   <div className="admin-nav-footer"><Link href="/">View storefront ↗</Link>{children}</div>
  </div>
 </div>;
}

/* The tab row for the section you are in. Rendered next to the page content rather than in the
   sidebar, so a section with eleven screens costs eleven links on that section's pages only, and
   nothing anywhere else. A section with a single screen shows no tabs at all. */
export function SectionTabs(){
 const path=usePathname();
 const {section,tab}=locate(path??'');
 if(!section||section.tabs.length<2)return null;
 return <nav className="admin-section-tabs" aria-label={section.name+' screens'}>
  {section.tabs.map(t=>
   <Link href={t.href} key={t.href} aria-current={tab?.href===t.href?'page':undefined}>{t.name}</Link>)}
 </nav>;
}
