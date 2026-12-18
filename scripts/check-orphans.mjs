/* Finds modules under src/ that nothing reaches from an entry point.

   Why this exists: a master release is a full tree. If it is extracted ON TOP of an older
   checkout instead of replacing it, files deleted in the newer master survive. They are invisible
   until one of them references something the newer code renamed or removed, and then the Vercel
   build fails on a file that is not in the release at all — which is a confusing place to start
   debugging. This names them before the deploy instead.

   Run: node scripts/check-orphans.mjs [--fix] */

import {readdirSync,readFileSync,statSync,rmSync} from 'node:fs';
import {resolve,join,dirname,relative} from 'node:path';

const ROOT=process.cwd();
const SRC=join(ROOT,'src');

/* Next.js reaches these without anyone importing them, so they seed the walk. */
const ENTRY=/^(page|layout|route|loading|error|not-found|global-error|template|default|sitemap|robots|manifest|icon|apple-icon|opengraph-image|twitter-image|middleware|instrumentation)\.(tsx?|jsx?)$/;

/* Split on BOTH separators rather than on "/" alone, and rather than leaning on basename():
   this shipped splitting on a forward slash, so on Windows every path stayed one unsplit string,
   nothing matched, nothing seeded the walk, and all 300-odd project files were reported as
   orphans. basename() would fix it on Windows but still not on a POSIX machine handling a
   Windows-style path, and it would leave the bug untestable from Linux. */
export const isEntry=file=>ENTRY.test(String(file).split(/[\\/]/).pop()??'');

/* `ext` differs by caller: src/ holds .ts and .tsx, but scripts and tests are .mjs, and missing
   those made every module used only by a script or a test look orphaned. */
function walk(dir,out=[],ext=/\.(tsx?|jsx?)$/){
 for(const name of readdirSync(dir)){
  const p=join(dir,name);
  if(statSync(p).isDirectory()){walk(p,out,ext);continue}
  if(ext.test(name)&&!/\.d\.ts$/.test(name))out.push(p);
 }
 return out;
}

/* Resolve a relative specifier to a real file, trying the extensions Next allows. */
function resolveLocal(from,spec){
 if(!spec.startsWith('.'))return null;
 const base=resolve(dirname(from),spec).replace(/\.(tsx?|jsx?)$/,'');
 for(const ext of ['.ts','.tsx','.js','.jsx','/index.ts','/index.tsx'])
  {try{const p=base+ext;if(statSync(p).isFile())return p}catch{}}
 return null;
}

export function findOrphans(){
 const files=walk(SRC);
 const imports=new Map(files.map(f=>[f,[]]));
 for(const f of files){
  const src=readFileSync(f,'utf8');
  const specs=[...src.matchAll(/(?:from|import)\s*\(?\s*['"]([^'"]+)['"]/g)].map(m=>m[1]);
  imports.set(f,specs.map(s=>resolveLocal(f,s)).filter(Boolean));
 }

 /* Anything reachable from an entry point, or from a script or test outside src/. */
 const reached=new Set();
 const seeds=files.filter(isEntry);
 for(const dir of ['scripts','tests','print-agent','tools']){
  let outside=[];try{outside=walk(join(ROOT,dir),[],/\.(mjs|cjs|tsx?|jsx?)$/)}catch{}
  for(const f of outside)
   for(const m of [...readFileSync(f,'utf8').matchAll(/(?:from|import)\s*\(?\s*['"]([^'"]+)['"]/g)]){
    const t=resolveLocal(f,m[1]);if(t)seeds.push(t);
   }
 }
 const queue=[...seeds];
 while(queue.length){
  const f=queue.pop();
  if(!f||reached.has(f))continue;
  reached.add(f);
  for(const next of imports.get(f)??[])queue.push(next);
 }

 const orphans=files.filter(f=>!reached.has(f)).map(f=>relative(ROOT,f)).sort();

 const report=process.argv.includes('--report');
 if(!orphans.length){console.log('No orphaned modules. Every file under src/ is reachable.');process.exit(0)}

 console.log('Orphaned modules — nothing imports these, and no entry point reaches them:\n');
 for(const o of orphans)console.log('  '+o);
 console.log('\nThese are usually left over from extracting a release over an older checkout.');
 if(process.argv.includes('--fix')){
  for(const o of orphans)rmSync(join(ROOT,o),{force:true});
  console.log('\nRemoved '+orphans.length+' orphaned file(s). Re-run the build.');
  process.exit(0);
 }
 console.log('Re-run with --fix to delete them, after checking none is work in progress.');
 /* --report is for the build pipeline: say what was found, never fail the build. A false positive
    must not block a release. Without it, a non-zero exit makes this usable as a gate. */
 process.exit(report?0:1);
}

/* Only run when invoked directly, so a test can import isEntry and findOrphans without the
   script walking the tree and calling process.exit on import. */
import {fileURLToPath} from 'node:url';
if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url))findOrphans();
