import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const menu=readFileSync('src/app/mega-menu.tsx','utf8');
const sheet=readFileSync('src/app/shop-navigation.tsx','utf8');
const css=readFileSync('src/app/approved.css','utf8');
const shop=readFileSync('src/app/shop.tsx','utf8');

test('mega menu triggers are real buttons wired to one panel',()=>{
 assert.match(menu,/aria-expanded=\{openKey===key\}/);
 assert.match(menu,/aria-controls=\{panelId\}/);
 assert.match(menu,/role="region"/);
 // the panel is hidden rather than merely moved offscreen
 assert.match(menu,/hidden=\{!openKey\}/);
});

test('menu works without hover: click, arrow keys and Escape are all handled',()=>{
 assert.match(menu,/onClick=\{\(\)=>openKey===key\?close\(true\):openNow\(key\)\}/);
 assert.match(menu,/ArrowRight'\|\|e\.key==='ArrowLeft'/);
 assert.match(menu,/e\.key==='Escape'/);
 // hover only applies where the pointer can hover
 assert.match(menu,/\(hover:hover\) and \(pointer:fine\)/);
 assert.match(menu,/if\(!pointerFine\)return;/);
});

test('Escape does not re-open the panel through the trigger focus handler',()=>{
 // focus must move outside the state updater, and focusing a trigger must not reopen
 assert.match(menu,/setOpenKey\(null\);\s*\n?\s*if\(refocus&&key\)/);
 assert.doesNotMatch(menu,/onFocus=\{\(\)=>pointerFine&&openKey/);
});

test('menu counts come from the published catalogue, never invented',()=>{
 assert.match(shop,/const menuCounts:MenuCounts=/);
 assert.match(shop,/for\(const p of sorted\)/);
 // a zero count renders nothing rather than a fake number
 assert.match(menu,/catCount\(k\.id\)>0&&<em>/);
 assert.match(menu,/brandCount\(b\.id\)>0&&<em>/);
});

test('brand and category lists wrap instead of overflowing the panel',()=>{
 assert.match(css,/\.ap-mega-brands\{display:grid;grid-template-columns:repeat\(auto-fill,minmax\(165px,1fr\)\)/);
 assert.match(css,/\.ap-sheet-brands\{display:grid;grid-template-columns:repeat\(auto-fill,minmax\(140px,1fr\)\)/);
 assert.match(css,/\.mk-store \.ap-mega \.ap-mega-brands a\{[^}]*white-space:normal/s);
});

test('panel columns survive the generic element rules in style.css',()=>{
 // style.css sets aside{position:fixed} and section{padding:35px 6%}
 assert.doesNotMatch(menu,/<aside/);
 assert.match(css,/\.mk-store \.ap-mega section\{padding:0 0 8px;margin:0\}/);
 assert.match(css,/\.ap-mega-aside,\.ap-mega-panel \.ap-mega-aside\{position:static/);
});

test('small screens get an expandable sheet with one scroll region',()=>{
 assert.match(sheet,/aria-expanded=\{open\}/);
 assert.match(sheet,/ap-sheet-scroll/);
 assert.match(css,/\.ap-sheet-scroll\{flex:1;min-height:0;overflow-y:auto/);
 // every category still reachable as a whole, not only its children
 assert.match(sheet,/All \{c\.name\}/);
});
