import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,readdirSync} from 'node:fs';
import {join,posix,sep} from 'node:path';

const read=p=>readFileSync(p,'utf8');

/* Cross-platform directory walk. The earlier version shelled out to `find`, which does not exist
   on Windows, where this project is actually developed. Paths are normalised to forward slashes
   so the assertions below read the same on every platform. */
function walk(dir,match,out=[]){
 for(const entry of readdirSync(dir,{withFileTypes:true})){
  const full=join(dir,entry.name);
  if(entry.isDirectory())walk(full,match,out);
  else if(!match||match(entry.name))out.push(full.split(sep).join(posix.sep));
 }
 return out;
}

test('combos degrades honestly instead of throwing when the catalogue cannot be read',()=>{
 const server=read('src/lib/combo-server.ts');
 const page=read('src/app/combos/page.tsx');
 assert.match(server,/if\(!databaseConfigured\(\)\)throw Error\('Database unavailable'\)/);
 assert.match(page,/\.catch\(\(\)=>\(\{combos:\[\]/);
 assert.match(page,/unavailable\?<p role="alert">Tool combinations are temporarily unavailable/);
 assert.match(page,/:!combos\.length\?<p>No published combinations yet/);
});

test('the approved brand font and surface apply to every page, not only the storefront',()=>{
 const css=read('src/app/approved.css');
 assert.match(css,/\nbody\{\n font-family:'Inter'/);
 assert.match(css,/background:#f2f4f7;color:#16202e;/);
});

test('every internal link in the app resolves to a route or a shipped public file',()=>{
 const files=walk('src/app',n=>n.endsWith('.tsx'));
 const routes=new Set(walk('src/app',n=>n==='page.tsx'||n==='route.ts')
  .map(f=>f.replace(/^src\/app/,'').replace(/\/(page\.tsx|route\.ts)$/,'')||'/'));
 const publicFiles=new Set(walk('public').map(f=>f.replace(/^public/,'')));
 const dynamic=[...routes].filter(r=>r.includes('['));
 const resolves=href=>{
  const path=href.split('?')[0].split('#')[0].replace(/\/$/,'')||'/';
  if(routes.has(path)||publicFiles.has(path))return true;
  const segs=path.split('/');
  return dynamic.some(d=>{const ds=d.split('/');
   return ds.length===segs.length&&ds.every((s,i)=>s.startsWith('[')||s===segs[i])});
 };
 const dead=[];
 for(const f of files)
  for(const m of read(f).matchAll(/href=["'](\/[^"'{}\s]*)["']/g))
   if(!resolves(m[1]))dead.push(`${f} -> ${m[1]}`);
 assert.deepEqual(dead,[],'internal links with no route or public file');
});

test('the test suite itself runs on Windows: no shelled-out POSIX utilities',()=>{
 const suites=walk('tests',n=>n.endsWith('.mjs'));
 const offenders=[];
 for(const f of suites){
  const src=read(f);
  if(/execSync\(\s*['"`](find|ls|grep|cat|sed|awk|rm|cp)\b/.test(src))offenders.push(f);
 }
 assert.deepEqual(offenders,[],'tests must traverse with node:fs, not POSIX shell commands');
});

test('the offers filter is applied by the server, not only by a mount-time URL read',()=>{
 const page=read('src/app/shop/page.tsx');
 const shop=read('src/app/shop.tsx');
 assert.match(page,/offersOnly=params\.offers==='1'/);
 assert.match(page,/initialOffersOnly=\{offersOnly\}/);
 // the key must change with the filter, or React keeps the previous filter state mounted
 assert.match(page,/key=\{q\+'\|'\+category\+'\|'\+\(offersOnly\?'offers':'all'\)\}/);
 assert.match(shop,/\[discountOnly,setDiscountOnly\]=useState\(initialOffersOnly\)/);
});
