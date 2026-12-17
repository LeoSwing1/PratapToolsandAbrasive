'use client';
import {useState} from 'react';
import Link from 'next/link';
import type {LaunchCheck,LaunchSummary} from '../../../lib/launch-core';

/* The owner-facing readiness board.

   Every unfinished row opens the same dialog, which answers the three questions an owner asks:
   what is missing, why that stops them, and which field fixes it — then sends them straight to
   that form. This replaces the Next.js runtime error screens that used to appear when a workflow
   was started with a required field unset: the check is made here, before the workflow runs. */
export default function LaunchBoard({checks,summary}:{checks:LaunchCheck[];summary:LaunchSummary}){
 const [open,setOpen]=useState<LaunchCheck|null>(null);
 const groups=[...new Set(checks.map(c=>c.group))];

 return <>
  <section className="admin-panel pt-launch-summary">
   <div className="pt-launch-score" role="img" aria-label={`${summary.ready} of ${summary.total} checks complete`}>
    <strong>{summary.percent}%</strong><small>{summary.ready} / {summary.total} complete</small>
   </div>
   <div className="pt-launch-verdict">
    {summary.canLaunch
     ? <p className="pt-launch-ok">Every blocking requirement is satisfied. Remaining items are recommended, not blocking.</p>
     : <p className="pt-launch-blocked"><strong>{summary.blocking.length} requirement{summary.blocking.length===1?'':'s'} must be completed before taking real orders.</strong></p>}
    {!!summary.recommended.length&&<p className="pt-launch-note">{summary.recommended.length} recommended item{summary.recommended.length===1?'':'s'} outstanding: {summary.recommended.join(', ')}.</p>}
    <p className="pt-launch-note">A configuration check is not proof that an external provider works. Payment, courier, email and printing still need a live test each.</p>
   </div>
  </section>

  {groups.map(group=>{
   const rows=checks.filter(c=>c.group===group);
   const done=rows.filter(c=>c.ok).length;
   return <section className="admin-panel pt-launch-group" key={group}>
    <h2>{group} <small>{done}/{rows.length}</small></h2>
    <ul className="pt-launch-list">
     {rows.map(c=><li key={c.name} className={c.ok?'pt-launch-row is-ok':`pt-launch-row is-${c.severity}`}>
      <span className="pt-launch-state" aria-hidden="true">{c.ok?'✓':c.severity==='blocking'?'!':'•'}</span>
      <span className="pt-launch-text">
       <strong>{c.name}</strong>
       <small>{c.detail}</small>
      </span>
      <span className="pt-launch-tag">{c.ok?'Ready':c.severity==='blocking'?'Blocking':'Recommended'}</span>
      {c.ok
       ? <Link className="pt-launch-open" href={c.href}>Review</Link>
       : <button type="button" className="pt-launch-fix" onClick={()=>setOpen(c)}>Fix now</button>}
     </li>)}
    </ul>
   </section>;
  })}

  {open&&<div className="pt-launch-scrim" role="presentation" onClick={e=>{if(e.target===e.currentTarget)setOpen(null)}}>
   <div className="pt-launch-dialog" role="dialog" aria-modal="true" aria-labelledby="pt-launch-dialog-title">
    <h3 id="pt-launch-dialog-title">{open.name}</h3>
    <dl>
     <dt>What is missing</dt><dd>{open.detail}</dd>
     <dt>Why this stops you</dt><dd>{open.blocker}</dd>
     <dt>What is required</dt><dd>{open.requirement}</dd>
    </dl>
    <div className="pt-launch-dialog-actions">
     <Link className="pt-launch-go" href={open.href}>{open.action} →</Link>
     <button type="button" onClick={()=>setOpen(null)}>Close</button>
    </div>
   </div>
  </div>}
 </>;
}
