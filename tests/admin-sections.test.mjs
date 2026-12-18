import test from 'node:test';
import assert from 'node:assert/strict';
import {existsSync} from 'node:fs';
import {ADMIN_SECTIONS,ADMIN_OVERVIEW,locate,allAdminHrefs} from '../src/lib/admin-sections-core.ts';

test('the sidebar is twelve sections, not a list of every page', () => {
 assert.equal(ADMIN_SECTIONS.length,12);
 assert.deepEqual(ADMIN_SECTIONS.map(s=>s.name),
  ['Orders','Products','Purchases','Stock','Billing','Dispatch','Returns','Finance','Customers','Staff','Marketing','Settings']);
});

test('every section landing page is one of its own tabs', () => {
 for(const s of ADMIN_SECTIONS)
  assert.ok(s.tabs.some(t=>t.href===s.href),s.name+' lands on a page outside its own tabs');
});

test('every route the sidebar offers is a real admin page', () => {
 for(const href of allAdminHrefs()){
  const page='src/app'+href+'/page.tsx';
  assert.ok(existsSync(href==='/admin'?'src/app/admin/page.tsx':page),'missing page for '+href);
 }
});

test('no page is reachable from two different sections', () => {
 const seen=new Map();
 for(const s of ADMIN_SECTIONS)for(const t of s.tabs){
  assert.equal(seen.get(t.href),undefined,t.href+' appears in both '+seen.get(t.href)+' and '+s.name);
  seen.set(t.href,s.name);
 }
});

test('a path resolves to the most specific tab that owns it', () => {
 assert.equal(locate('/admin/inventory/lots').tab.href,'/admin/inventory/lots');
 assert.equal(locate('/admin/inventory/lots').section.name,'Stock');
 assert.equal(locate('/admin/inventory').tab.href,'/admin/inventory');
 assert.equal(locate('/admin/inventory/purchases').section.name,'Purchases','purchases is its own section, not a stock tab');
 assert.equal(locate('/admin/bank/shiprocket').tab.href,'/admin/bank/shiprocket');
 assert.equal(locate('/admin/catalogue/handover').section.name,'Products');
});

test('a detail route resolves to the section that owns it', () => {
 assert.equal(locate('/admin/orders/9f2a9c10-7b4e-4d2a-9f31-5c8e2d6a1b04').section.name,'Orders');
 assert.equal(locate('/admin/inventory/purchases/new').section.name,'Purchases');
 assert.equal(locate('/admin/catalogue/handover/bulk').section.name,'Products');
});

test('the overview is its own entry and not a section', () => {
 assert.equal(locate('/admin').tab,ADMIN_OVERVIEW);
 assert.equal(locate('/admin').section,null);
});

test('an unknown admin path resolves to nothing rather than guessing a section', () => {
 assert.deepEqual(locate('/admin/does-not-exist'),{section:null,tab:null});
 assert.deepEqual(locate('/admin/login'),{section:null,tab:null},'sign-in is not a workspace screen');
});

test('the sidebar is materially shorter than the page count it covers', () => {
 const pages=allAdminHrefs().length;
 assert.ok(ADMIN_SECTIONS.length*4<pages,'twelve sections should cover far more pages than they list');
 assert.ok(pages>=45,'the consolidation must still reach the existing workspace, not hide it');
});
