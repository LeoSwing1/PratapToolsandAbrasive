import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,existsSync} from 'node:fs';

const read=p=>readFileSync(p,'utf8');
const splash=read('src/app/splash.tsx');
const progress=read('src/app/route-progress.tsx');
const css=read('src/app/approved.css');

test('the welcome screen plays once per session and never on every navigation',()=>{
 assert.match(splash,/let introShown=false/);
 assert.match(splash,/sessionStorage\.getItem\('pt-intro-seen'\)/);
 assert.match(splash,/sessionStorage\.setItem\('pt-intro-seen','1'\)/);
 // a module flag alone would reset on reload; the stored flag alone would miss client navigation
 assert.match(splash,/if\(!enabled\|\|!logo\|\|introShown\)return;/);
});

test('the welcome screen is owner-gated and respects reduced motion',()=>{
 assert.match(splash,/prefers-reduced-motion: reduce/);
 assert.match(read('src/app/page.tsx'),/enabled=\{market\.settings\.splash&&market\.settings\.motion\}/);
 assert.match(css,/@media\(prefers-reduced-motion:reduce\)\{\n \.pt-intro-screen/);
});

test('the welcome screen can always be dismissed and cannot trap the visitor',()=>{
 assert.match(splash,/e\.key==='Escape'/);
 assert.match(splash,/className="pt-intro-skip"/);
 assert.match(splash,/onClick=\{dismiss\}/);          // clicking the backdrop leaves
 // timers are scheduled per phase so a double-invoked effect cannot strand the overlay
 assert.match(splash,/if\(state!=='playing'\)return;[\s\S]*?return \(\)=>clearTimeout\(t\);/);
 assert.match(splash,/if\(state!=='leaving'\)return;[\s\S]*?return \(\)=>clearTimeout\(t\);/);
});

test('the navigation progress bar is decorative and never blocks input',()=>{
 assert.match(progress,/aria-hidden="true"/);
 assert.match(css,/\.pt-route-progress\{position:fixed;[^}]*pointer-events:none/);
 assert.match(progress,/prefers-reduced-motion: reduce/);
 assert.match(css,/@media\(prefers-reduced-motion:reduce\)\{[\s\S]{0,400}?\.pt-route-progress\{display:none\}/);
 // only same-origin, plain left clicks start it
 assert.match(progress,/url\.origin!==window\.location\.origin/);
 assert.match(progress,/e\.metaKey\|\|e\.ctrlKey\|\|e\.shiftKey\|\|e\.altKey/);
});

test('every slow route has a branded loading state',()=>{
 for(const route of ['shop','shop/brand/[slug]','shop/category/[slug]','product/[id]',
                     'combos','track','checkout','compare','reference-catalogue'])
  assert.ok(existsSync(`src/app/${route}/loading.tsx`),`missing loading.tsx for /${route}`);
 const skeletons=read('src/app/route-skeletons.tsx');
 assert.match(skeletons,/aria-busy="true"/);
 assert.match(skeletons,/aria-hidden="true"/);
});

test('motion is scoped to the brand palette and reduced-motion safe',()=>{
 // electric blue accents on navy/red, not a new palette
 assert.match(css,/\.pt-powerline\{[\s\S]*?#2f9bff/);
 for(const rule of ['.pt-powerline','.pt-route-progress','.pt-gallery-main img'])
  assert.ok(css.includes(rule),`${rule} missing`);
 const reduced=css.slice(css.indexOf('@media(prefers-reduced-motion:reduce)'));
 assert.ok(reduced.includes('.pt-powerline'),'power lines must stop under reduced motion');
});
