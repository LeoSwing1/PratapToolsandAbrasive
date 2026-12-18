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
