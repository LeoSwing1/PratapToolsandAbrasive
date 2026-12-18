/* The admin has six sections. That is the whole navigation.

   The workspace had grown to 65 pages and a sidebar of 54 links, built around operations a
   traditional tools shop does not run: lot-level costing, supplier procurement approval chains,
   a separate printing panel, a separate automation dashboard, training modules and two
   merchandising studios. The owner has to add products, take orders, pack them, print a label,
   issue a GST invoice and read a daily summary. Six sections cover that.

   What the owner sees is six entries. Inside a section, the screens that belong to it appear as
   a tab row. Routes are unchanged: this is navigation, and a page that is no longer listed is
   still reachable by URL rather than deleted, so nothing that holds business records is lost.

   Pure data and one lookup, so the mapping is unit-tested rather than eyeballed. */

export type AdminTab={name:string;href:string};
export type AdminSection={name:string;href:string;tabs:AdminTab[]};

const tab=(name:string,href:string):AdminTab=>({name,href});

export const ADMIN_SECTIONS:AdminSection[]=[
 /* A. Dashboard — today's trading, what needs attention, recent orders. */
 {name:'Dashboard',href:'/admin',tabs:[tab('Dashboard','/admin')]},

 /* B. Products — one catalogue. Prices and stock live here, not in a separate inventory
    department, because to the owner they are columns of the same product. */
 {name:'Products',href:'/admin/catalogue',tabs:[
  tab('All products','/admin/catalogue'),
  tab('Prices','/admin/pricing'),
  tab('Stock','/admin/inventory'),
  tab('Import / export','/admin/catalogue/import')]},

 /* C. Brands & categories. */
 {name:'Brands & categories',href:'/admin/taxonomy',tabs:[
  tab('Brands & categories','/admin/taxonomy')]},

 /* D. Orders — the unified section. Packing, dispatch, Shiprocket, labels, invoices, tracking
    and returns were five separate dashboards; an order moves through all of them, so they are
    tabs of one section rather than places to go hunting. */
 {name:'Orders',href:'/admin/orders',tabs:[
  tab('All orders','/admin/orders'),
  tab('Pack & dispatch','/admin/dispatch'),
  tab('Shipment tracking','/admin/tracking'),
  tab('Labels & invoices','/admin/print-centre'),
  tab('GST bills','/admin/billing/gst-bills'),
  tab('Returns & refunds','/admin/returns'),
  tab('Credit notes','/admin/credit-notes')]},

 /* E. Reports — sales, stock, payments, COD settlement, and the daily summary. */
 {name:'Reports',href:'/admin/finance',tabs:[
  tab('Sales & payments','/admin/finance'),
  tab('Period report','/admin/finance/period'),
  tab('COD settlement','/admin/bank'),
  tab('Customers','/admin/customers')]},

 /* F. Settings — business identity, GST, delivery, integrations, people, storefront content. */
 {name:'Settings',href:'/admin/settings',tabs:[
  tab('Business & GST','/admin/settings'),
  tab('Delivery & pickup','/admin/settings/delivery'),
  tab('Merchant profile','/admin/merchant'),
  tab('Storefront content','/admin/content'),
  tab('Business pages','/admin/pages'),
  tab('Users','/admin/employees'),
  tab('Integrations','/admin/integrations'),
  tab('Notifications','/admin/notifications'),
  tab('Production setup','/admin/launch')]},
];

/* Which section and tab a path belongs to. The longest matching tab href wins, so
   /admin/finance/period resolves to the period tab rather than to /admin/finance, and an
   unlisted detail route such as /admin/orders/<id> still resolves to the section that owns it.

   A page that is no longer in the navigation — the procurement, lot, commissioning, training,
   campaign-studio and lab screens — resolves to no section. It still renders if its URL is
   opened directly; it simply is not part of the owner's six. */
export function locate(path:string){
 let best:{section:AdminSection;tab:AdminTab}|null=null;
 for(const section of ADMIN_SECTIONS)for(const t of section.tabs){
  if(path!==t.href&&!path.startsWith(t.href+'/'))continue;
  /* /admin is the Dashboard's own href and a prefix of every other path, so it only matches
     exactly, never as a prefix. */
  if(t.href==='/admin'&&path!=='/admin')continue;
  if(!best||t.href.length>best.tab.href.length)best={section,tab:t};
 }
 return best??{section:null,tab:null};
}

export const allAdminHrefs=()=>ADMIN_SECTIONS.flatMap(s=>s.tabs.map(t=>t.href));
