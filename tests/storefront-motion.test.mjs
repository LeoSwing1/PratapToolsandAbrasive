import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,existsSync} from 'node:fs';

const read=p=>readFileSync(p,'utf8');
const splash=read('src/app/splash.tsx');
const progress=read('src/app/route-progress.tsx');
const css=read('src/app/approved.css');

test('each new home visit gets one reveal without a session flag or generic loader',()=>{
 const home=read('src/app/page.tsx');
 assert.doesNotMatch(splash,/sessionStorage|localStorage|introShown|pt-intro-seen/);
 assert.match(splash,/useState\(true\)/);
 assert.match(splash,/pageshow/);
 assert.equal(home.match(/<Splash\b/g)?.length,1);
 assert.doesNotMatch(read('src/app/layout.tsx')+progress+read('src/app/loading.tsx'),/<Splash\b/);
 assert.doesNotMatch(progress+home,/BrandLoader/);
 assert.match(css,/animation:pt-home-reveal \.68s/);
 assert.match(css,/100%\{opacity:0;visibility:hidden;pointer-events:none\}/);
});

test('the welcome screen is owner-gated and respects reduced motion',()=>{
 assert.match(splash,/prefers-reduced-motion: reduce/);
 assert.match(read('src/app/page.tsx'),/enabled=\{settings\.splash&&settings\.motion\}/);
 assert.match(css,/@media\(prefers-reduced-motion:reduce\)\{\n \.pt-intro-screen\{display:none\}/);
});

test('the welcome screen can always be dismissed and cannot trap the visitor',()=>{
 assert.match(splash,/e\.key==='Escape'/);
 assert.match(splash,/className="pt-intro-skip"/);
 assert.match(splash,/onClick=\{dismiss\}/);
 assert.match(splash,/onAnimationEnd=\{e=>\{if\(e.target===e.currentTarget\)dismiss\(\)/);
 assert.match(splash,/setTimeout\(\(\)=>setVisible\(false\),850\)/);
 assert.match(splash,/return \(\)=>clearTimeout\(timer\)/);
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
