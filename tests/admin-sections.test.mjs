import test from 'node:test';
import assert from 'node:assert/strict';
import {existsSync} from 'node:fs';
import {ADMIN_SECTIONS,locate,allAdminHrefs} from '../src/lib/admin-sections-core.ts';

test('the admin has exactly the six mandated sections, in order', () => {
 assert.equal(ADMIN_SECTIONS.length,6);
 assert.deepEqual(ADMIN_SECTIONS.map(s=>s.name),
  ['Dashboard','Products','Brands & categories','Orders','Reports','Settings']);
});

test('the procurement, lot and lab screens are out of the navigation', () => {
 /* Explicitly dropped: lot-based inventory, supplier procurement, the commissioning wizard,
    training, the campaign and marketplace studios, the workflow and sandbox labs, and the
    separate printing-profiles panel. Each page still answers on its URL; none is a section. */
 const listed=allAdminHrefs();
 for(const gone of ['/admin/inventory/purchases','/admin/inventory/lots','/admin/inventory/receiving',
                    '/admin/commissioning','/admin/campaigns','/admin/marketplace','/admin/combos',
                    '/admin/relationships','/admin/workflow-test','/admin/cashfree-sandbox',
                    '/admin/print-centre/profiles','/admin/catalogue/release','/admin/catalogue/handover',
                    '/admin/operations/batch','/admin/fulfillment/mixed','/admin/worklist',
                    '/admin/commerce-workflow','/admin/retail-quote','/admin/staff','/admin/coupons'])
  assert.ok(!listed.includes(gone),gone+' is still in the navigation');
});

test('an unlisted page with no listed parent resolves to no section', () => {
 for(const p of ['/admin/commissioning','/admin/campaigns','/admin/workflow-test','/admin/combos'])
  assert.deepEqual(locate(p),{section:null,tab:null},p+' should belong to no section');
 /* A removed screen that sits UNDER a listed one, such as /admin/inventory/purchases, still
    resolves to that parent. It is reachable by URL and showing its parent's nav is more use
    than showing none; what matters is that it is not listed, which the test above covers. */
 assert.equal(locate('/admin/inventory/purchases').section.name,'Products');
});

test('packing, dispatch, labels, invoices and returns are all inside Orders', () => {
 const orders=ADMIN_SECTIONS.find(s=>s.name==='Orders');
 for(const href of ['/admin/orders','/admin/dispatch','/admin/tracking','/admin/print-centre',
                    '/admin/billing/gst-bills','/admin/returns','/admin/credit-notes'])
  assert.ok(orders.tabs.some(t=>t.href===href),href+' is not reachable from Orders');
});

test('prices and stock sit with the products, not in a department of their own', () => {
 const products=ADMIN_SECTIONS.find(s=>s.name==='Products');
 for(const href of ['/admin/catalogue','/admin/pricing','/admin/inventory','/admin/catalogue/import'])
  assert.ok(products.tabs.some(t=>t.href===href),href+' is not reachable from Products');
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
 assert.equal(locate('/admin/catalogue/import').tab.href,'/admin/catalogue/import');
 assert.equal(locate('/admin/catalogue/import').section.name,'Products');
 assert.equal(locate('/admin/catalogue').tab.href,'/admin/catalogue');
 assert.equal(locate('/admin/finance/period').tab.href,'/admin/finance/period','not the Sales & payments tab');
 assert.equal(locate('/admin/settings/delivery').tab.href,'/admin/settings/delivery');
 assert.equal(locate('/admin/billing/gst-bills').section.name,'Orders');
});

test('a detail route resolves to the section that owns it', () => {
 assert.equal(locate('/admin/orders/9f2a9c10-7b4e-4d2a-9f31-5c8e2d6a1b04').section.name,'Orders');
 assert.equal(locate('/admin/orders/9f2a9c10-7b4e-4d2a-9f31-5c8e2d6a1b04').tab.href,'/admin/orders');
 assert.equal(locate('/admin/catalogue/import').section.name,'Products');
});

test('the dashboard is a section and /admin never swallows another path', () => {
 assert.equal(locate('/admin').section.name,'Dashboard');
 assert.equal(locate('/admin/orders').section.name,'Orders','/admin must not match as a prefix');
 assert.equal(locate('/admin/settings').section.name,'Settings');
});

test('an unknown admin path resolves to nothing rather than guessing a section', () => {
 assert.deepEqual(locate('/admin/does-not-exist'),{section:null,tab:null});
 assert.deepEqual(locate('/admin/login'),{section:null,tab:null},'sign-in is not a workspace screen');
});

test('the navigation stays small enough to read at a glance', () => {
 assert.ok(allAdminHrefs().length<=30,'six sections must not become fifty links again');
 for(const s of ADMIN_SECTIONS)
  assert.ok(s.tabs.length<=10,s.name+' has too many tabs to scan');
});
