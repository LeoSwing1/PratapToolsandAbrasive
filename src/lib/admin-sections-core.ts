/* The admin workspace grew to 65 pages and a sidebar of 54 links. Every link was markup on every
   admin page load, and the owner had to read the whole list to find one screen.

   This collapses it to twelve sections. Nothing is deleted and no route changes: each section
   names one landing page plus the related pages, which are shown as tabs once you are inside that
   section. So the sidebar renders twelve links instead of fifty-four, and a page that used to be
   buried in a long list is now one of a handful of tabs under a heading that says what it is for.

   Pure data and one lookup, so the mapping is unit-tested rather than eyeballed. */

export type AdminTab={name:string;href:string};
export type AdminSection={name:string;href:string;tabs:AdminTab[]};

const tab=(name:string,href:string):AdminTab=>({name,href});

export const ADMIN_OVERVIEW:AdminTab=tab('Overview','/admin');

export const ADMIN_SECTIONS:AdminSection[]=[
 {name:'Orders',href:'/admin/orders',tabs:[
  tab('All orders','/admin/orders'),
  tab('Action centre','/admin/worklist'),
  tab('Purchase to dispatch','/admin/commerce-workflow'),
  tab('Retail quotation','/admin/retail-quote')]},
 {name:'Products',href:'/admin/catalogue',tabs:[
  tab('Catalogue & stock','/admin/catalogue'),
  tab('Commissioning','/admin/commissioning'),
  tab('Commercial publication','/admin/catalogue/release'),
  tab('Client catalogue review','/admin/catalogue/handover'),
  tab('Bulk import','/admin/catalogue/import'),
  tab('Reference catalogue & images','/admin/reference-catalogue'),
  tab('Brands & categories','/admin/taxonomy'),
  tab('Tool combinations','/admin/combos'),
  tab('Technical relationships','/admin/relationships')]},
 {name:'Purchases',href:'/admin/inventory/purchases',tabs:[
  tab('Supplier purchases','/admin/inventory/purchases'),
  tab('Receive stock','/admin/inventory/receiving')]},
 {name:'Stock',href:'/admin/inventory',tabs:[
  tab('Inventory history','/admin/inventory'),
  tab('FIFO lots & cost evidence','/admin/inventory/lots'),
  tab('Pricing & margins','/admin/pricing'),
  tab('Offline retail prices','/admin/pricing/offline')]},
 {name:'Billing',href:'/admin/print-centre',tabs:[
  tab('Billing & print centre','/admin/print-centre'),
  tab('GST bills','/admin/billing/gst-bills'),
  tab('Printer profiles','/admin/print-centre/profiles'),
  tab('Credit notes','/admin/credit-notes')]},
 {name:'Dispatch',href:'/admin/operations',tabs:[
  tab('Dispatch & billing','/admin/operations'),
  tab('Packing & pickup','/admin/dispatch'),
  tab('Shipment tracking','/admin/tracking'),
  tab('Courier policies','/admin/fulfillment'),
  tab('Mixed packages','/admin/fulfillment/mixed'),
  tab('Batch operations','/admin/operations/batch')]},
 {name:'Returns',href:'/admin/returns',tabs:[
  tab('Returns & refunds','/admin/returns'),
  tab('Reviews','/admin/reviews')]},
 {name:'Finance',href:'/admin/finance',tabs:[
  tab('Finance','/admin/finance'),
  tab('Period report','/admin/finance/period'),
  tab('Bank reconciliation','/admin/bank'),
  tab('Settlement allocations','/admin/bank/allocations'),
  tab('Shiprocket remittances','/admin/bank/shiprocket')]},
 {name:'Customers',href:'/admin/customers',tabs:[
  tab('Customers','/admin/customers')]},
 {name:'Staff',href:'/admin/staff',tabs:[
  tab('Employee operations','/admin/staff'),
  tab('Employees','/admin/employees'),
  tab('Security','/admin/security')]},
 {name:'Marketing',href:'/admin/campaigns',tabs:[
  tab('Campaign studio','/admin/campaigns'),
  tab('Marketplace studio','/admin/marketplace'),
  tab('Coupons','/admin/coupons'),
  tab('Storefront content','/admin/content'),
  tab('Business pages','/admin/pages')]},
 {name:'Settings',href:'/admin/settings',tabs:[
  tab('Settings','/admin/settings'),
  tab('Delivery zones','/admin/settings/delivery'),
  tab('Merchant profile','/admin/merchant'),
  tab('Integrations','/admin/integrations'),
  tab('Automation','/admin/automation'),
  tab('Communications','/admin/communications'),
  tab('Owner alerts & billing','/admin/owner'),
  tab('Notifications','/admin/notifications'),
  tab('Production setup','/admin/launch'),
  tab('Cashfree sandbox lab','/admin/cashfree-sandbox'),
  tab('Workflow test lab','/admin/workflow-test')]},
];

/* Which section and tab a path belongs to. The longest matching tab href wins, so
   /admin/inventory/lots resolves to the lots tab rather than to /admin/inventory, and an unlisted
   detail route such as /admin/orders/<id> still resolves to the section that owns it. */
export function locate(path:string){
 if(path==='/admin')return {section:null,tab:ADMIN_OVERVIEW};
 let best:{section:AdminSection;tab:AdminTab}|null=null;
 for(const section of ADMIN_SECTIONS)for(const t of section.tabs){
  if(path!==t.href&&!path.startsWith(t.href+'/'))continue;
  if(!best||t.href.length>best.tab.href.length)best={section,tab:t};
 }
 return best?{section:best.section,tab:best.tab}:{section:null,tab:null};
}

/* Every route the sidebar can reach, for the test that checks each one is a real page. */
export const allAdminHrefs=()=>[ADMIN_OVERVIEW.href,...ADMIN_SECTIONS.flatMap(s=>s.tabs.map(t=>t.href))];
