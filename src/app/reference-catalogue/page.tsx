import {referenceShoppingLinks} from '../../lib/reference-commerce';
import Link from 'next/link';
import {db} from '../../lib/db';
export const dynamic='force-dynamic';
export const metadata={title:'Tools by model | NEW PRATAP TOOL & ABRASIVE',description:'Explore approved tool model references and enquire about pricing and availability.'};
const PAGE_SIZE=24;
export default async function Page({searchParams}:{searchParams:Promise<{q?:string;brand?:string;page?:string}>}){
 const {q='',brand='',page=''}=await searchParams;
 let result;
 try{result=await db().from('catalogue_references').select('id,candidate_key,brand,model,name,category,image_path').eq('visible',true).order('brand').order('model').limit(500)}
 catch{return <main className="pt-reference"><p>Catalogue temporarily unavailable.</p><Link href="/shop">Shop</Link></main>;}
 if(result.error)return <main className="pt-reference"><p>Catalogue temporarily unavailable.</p><Link href="/shop">Shop</Link></main>;
 const all=result.data??[];
 const rows=all.filter(r=>(!brand||r.brand===brand)&&[r.name,r.brand,r.model,r.category].join(' ').toLowerCase().includes(q.toLowerCase()));
 const pages=Math.max(1,Math.ceil(rows.length/PAGE_SIZE));
 const current=Math.min(Math.max(1,Number(page)||1),pages);
 const shown=rows.slice((current-1)*PAGE_SIZE,current*PAGE_SIZE);
 const links=await referenceShoppingLinks(shown);
 const pageHref=(n:number)=>'/reference-catalogue?'+new URLSearchParams({...(q?{q}:{}),...(brand?{brand}:{}),...(n>1?{page:String(n)}:{})}).toString();
 const first=rows.length?(current-1)*PAGE_SIZE+1:0;
 return <main className="pt-reference">
  <nav><Link href="/">Home</Link> / <Link href="/shop">Shop</Link> / Model catalogue</nav>
  <header className="pt-reference-hero"><span className="pt-reference-glow">MODEL DISCOVERY</span><h1>Find the right tool.</h1><p>Explore reviewed models. Shop approved commercial products; other models are enquiry-only, not live stock listings.</p></header>
  <form className="pt-reference-filter"><label>Search models<input name="q" defaultValue={q} placeholder="Brand, model or tool"/></label><label>Brand<select name="brand" defaultValue={brand}><option value="">All brands</option>{[...new Set(all.map(r=>r.brand))].map(b=><option key={b}>{b}</option>)}</select></label><button>Search</button></form>
  <p>{rows.length?`Showing ${first}–${first+shown.length-1} of ${rows.length} model references`:'0 model references'}</p>
  <div className="pt-reference-grid">{shown.map(r=><article key={r.id} className="pt-reference-card"><div className="pt-reference-photo">{r.image_path?<img src={'/api/reference-photo/'+r.id+'?v='+encodeURIComponent(r.image_path)} alt={r.brand+' '+r.model} loading="lazy"/>:<span className="pt-model-photo-pending"><svg viewBox="0 0 48 48" width="32" height="32" fill="none" stroke="currentColor" strokeWidth="1.5" aria-hidden="true"><path d="M5 13 24 3l19 10v22L24 45 5 35zM5 13l19 10 19-10M24 23v22"/></svg><strong>{r.brand}</strong><small>Exact photograph pending</small></span>}</div><small className="pt-model-brand">{r.brand} · {r.category}</small><h2>{r.model}</h2><p>{r.name}</p><Link className="pt-reference-cta" href={links.get(r.candidate_key)??('/enquire?'+new URLSearchParams({kind:'Product availability',brand:r.brand,item:r.model}))}>{links.has(r.candidate_key)?'Shop this tool →':'Request price & availability →'}</Link></article>)}</div>
  {pages>1&&<nav className="pt-pagination" aria-label="Model catalogue pages">{current>1?<Link href={pageHref(current-1)}>Previous</Link>:<span aria-disabled="true">Previous</span>}<span>{current} / {pages}</span>{current<pages?<Link href={pageHref(current+1)}>Next</Link>:<span aria-disabled="true">Next</span>}</nav>}
  {!rows.length&&<p>No matching approved model references. <Link href="/enquire">Ask our team.</Link></p>}
 </main>;
}
