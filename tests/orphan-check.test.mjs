import test from 'node:test';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,mkdirSync,writeFileSync,rmSync,cpSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';

function run(root){
 try{return {code:0,out:execFileSync('node',[join(process.cwd(),'scripts/check-orphans.mjs')],{cwd:root,encoding:'utf8'})}}
 catch(e){return {code:e.status,out:(e.stdout??'')+(e.stderr??'')}}
}

function fixture(files){
 const root=mkdtempSync(join(tmpdir(),'orphan-'));
 for(const [p,body] of Object.entries(files)){
  mkdirSync(join(root,p.split('/').slice(0,-1).join('/')),{recursive:true});
  writeFileSync(join(root,p),body);
 }
 return root;
}

test('the live tree has no orphaned modules', () => {
 const r=run(process.cwd());
 assert.equal(r.code,0,r.out);
 assert.match(r.out,/No orphaned modules/);
});

test('a module left behind by an older release is reported', () => {
 const root=fixture({
  'src/app/page.tsx':"import {a} from '../lib/used';export default function P(){return a}",
  'src/lib/used.ts':"export const a=1;",
  'src/lib/left-over.ts':"import {gone} from './used';export const b=gone;",
 });
 const r=run(root);
 assert.equal(r.code,1);
 assert.match(r.out,/src\/lib\/left-over\.ts/);
 assert.ok(!r.out.includes('src/lib/used.ts'),'a module an entry point reaches is not an orphan');
 rmSync(root,{recursive:true,force:true});
});

test('a module used only by a script or a test is not an orphan', () => {
 const root=fixture({
  'src/app/page.tsx':"export default function P(){return null}",
  'src/lib/script-only.ts':"export const a=1;",
  'src/lib/test-only.ts':"export const b=2;",
  'scripts/tool.mjs':"import {a} from '../src/lib/script-only.ts';console.log(a);",
  'tests/x.test.mjs':"import {b} from '../src/lib/test-only.ts';console.log(b);",
 });
 const r=run(root);
 assert.equal(r.code,0,r.out+'\n(.mjs seeds must be walked, or every script-only module looks dead)');
 rmSync(root,{recursive:true,force:true});
});

test('a module reached only through a dynamic import is not an orphan', () => {
 const root=fixture({
  'src/app/page.tsx':"export default async function P(){const m=await import('../lib/lazy');return m.a}",
  'src/lib/lazy.ts':"export const a=1;",
 });
 const r=run(root);
 assert.equal(r.code,0,r.out);
 rmSync(root,{recursive:true,force:true});
});

test('every Next entry-point filename seeds the walk', () => {
 for(const entry of ['page.tsx','layout.tsx','route.ts','loading.tsx','not-found.tsx','sitemap.ts','robots.ts']){
  const root=fixture({
   ['src/app/'+entry]:"import {a} from '../lib/dep';export default function X(){return a}",
   'src/lib/dep.ts':"export const a=1;",
  });
  const r=run(root);
  assert.equal(r.code,0,entry+' did not seed the walk:\n'+r.out);
  rmSync(root,{recursive:true,force:true});
 }
});

test('a chain of orphans is reported in full, not just its head', () => {
 const root=fixture({
  'src/app/page.tsx':"export default function P(){return null}",
  'src/lib/dead-one.ts':"import {b} from './dead-two';export const a=b;",
  'src/lib/dead-two.ts':"export const b=1;",
 });
 const r=run(root);
 assert.equal(r.code,1);
 assert.match(r.out,/dead-one\.ts/);
 assert.match(r.out,/dead-two\.ts/);
 rmSync(root,{recursive:true,force:true});
});

test('entry points are recognised with Windows backslash separators', async () => {
 /* This shipped broken. The seed filter split paths on "/", so on Windows every path was one
    unsplit string, nothing matched, nothing seeded the walk, and all 300-odd project files were
    reported as orphans. basename() handles both separators. */
 const {isEntry}=await import('../scripts/check-orphans.mjs');
 for(const p of ['src\\app\\page.tsx','src\\app\\admin\\layout.tsx','src\\app\\api\\cart\\route.ts',
                 'src\\app\\shop\\loading.tsx','src\\app\\sitemap.ts','src\\app\\robots.ts'])
  assert.equal(isEntry(p),true,'not recognised as an entry point on Windows: '+p);
 for(const p of ['src/app/page.tsx','src/app/admin/layout.tsx','src/app/api/cart/route.ts'])
  assert.equal(isEntry(p),true,'not recognised on POSIX: '+p);
 for(const p of ['src\\lib\\db.ts','src/lib/db.ts','src\\app\\shop.tsx','src\\app\\pages.tsx'])
  assert.equal(isEntry(p),false,'wrongly treated as an entry point: '+p);
});

test('--report never fails the build, a bare run does', () => {
 const root=fixture({
  'src/app/page.tsx':"export default function P(){return null}",
  'src/lib/dead.ts':"export const a=1;",
 });
 const bare=run(root);
 assert.equal(bare.code,1,'a bare run must be usable as a gate');
 const script=join(process.cwd(),'scripts/check-orphans.mjs');
 let reportCode=0;
 try{execFileSync('node',[script,'--report'],{cwd:root,encoding:'utf8'})}catch(e){reportCode=e.status}
 assert.equal(reportCode,0,'--report must never fail a build on a false positive');
 rmSync(root,{recursive:true,force:true});
});

test('the build pipeline script uses no POSIX-only shell syntax', async () => {
 /* "|| true" in clean:obsolete broke npm test and npm run build on Windows: cmd.exe has no
    `true`. npm scripts here must run unchanged on cmd.exe, PowerShell and sh. */
 const fs=await import('node:fs');
 const {scripts}=JSON.parse(fs.readFileSync('package.json','utf8'));
 for(const [name,cmd] of Object.entries(scripts)){
  assert.ok(!/\|\|\s*true\b/.test(cmd),name+' uses "|| true", which cmd.exe cannot run: '+cmd);
  assert.ok(!/(^|[^&|])\|[^|]/.test(cmd),name+' pipes, which behaves differently on cmd.exe: '+cmd);
  assert.ok(!/\$\(|`|\bexport \w+=|\b2>&1\b/.test(cmd),name+' uses POSIX shell syntax: '+cmd);
 }
});
