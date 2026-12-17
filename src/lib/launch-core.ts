import {prepaidAvailable,selectedPrepaidProvider} from './cashfree-lab-core.ts';
import {checkoutMode} from './cashfree-checkout-core.ts';
import {MIGRATION_COUNT} from './migration-manifest.ts';

export type LaunchData={administrators:number;published_products:number;sellable_products:number;products_missing_hsn:number;active_zones:number;cod_zones:number;unmapped_zones:number;checkout_enabled:boolean;prepaid_enabled:boolean;destination_guard:boolean;billing_approved:boolean;automation_enabled:boolean;auto_invoice:boolean;auto_shipment:boolean;package_profiles:number;last_worker_finished:string|null;last_worker_status:string|null;jobs_review:number;owner_alerts_review:number;print_jobs_waiting:number;media_bucket:boolean};

/* Added by migration 059. Optional throughout: a workspace that has not applied it yet shows
   these rows as "not available" rather than failing the whole dashboard. */
export type LaunchDetail={
 seller_name?:string|null;seller_address?:string|null;seller_gstin?:string|null;seller_state_code?:string|null;
 support_email?:string|null;support_phone?:string|null;
 products_with_photo?:number;products_missing_photo?:number;products_missing_specs?:number;
 products_missing_price?:number;products_out_of_stock?:number;
 reference_models?:number;reference_reviewed?:number;reference_with_photo?:number;reference_published?:number;
 staff_accounts?:number;schema_version?:number|null;
};

/* A check the owner can act on.

   `ok` answers "is this done". The rest answers the three questions the owner actually asks when
   it is not: what is missing, why that stops them, and which field fixes it. `href` is where the
   Fix Now button goes — the form that sets that field, not a general index page.

   `severity` separates what blocks taking real money ('blocking') from what merely should be
   done before launch ('recommended'), so the dashboard never tells an owner they cannot launch
   because of something optional. */
export type LaunchCheck={
 name:string;ok:boolean;detail:string;href:string;
 group:'Business'|'Catalogue'|'Payments'|'Fulfilment'|'Operations';
 severity:'blocking'|'recommended';
 requirement:string;
 blocker:string|null;
 action:string;
};

/* Read from the generated manifest, never written by hand. This previously said 59 while the
   project had shipped 060, 061 and 062, so a fully migrated workspace was reported as behind. */
const EXPECTED_MIGRATIONS=MIGRATION_COUNT;

export function launchChecks(d:LaunchData,env:Record<string,string|undefined>,now=Date.now(),detail:LaunchDetail={}):LaunchCheck[]{
 const present=(...keys:string[])=>keys.every(k=>!!env[k]?.trim());
 const workerAge=d.last_worker_finished?now-Date.parse(d.last_worker_finished):Infinity;
 const known=(v:unknown)=>v!==undefined&&v!==null;
 const mode=checkoutMode(env as NodeJS.ProcessEnv);
 const provider=selectedPrepaidProvider(env);
 const published=d.published_products??0;

 const identityMissing=[
  !detail.seller_name&&'registered business name',
  !detail.seller_gstin&&'GSTIN',
  !detail.seller_address&&'registered address',
  !detail.seller_state_code&&'state code',
 ].filter(Boolean) as string[];

 const row=(c:Omit<LaunchCheck,'blocker'>&{blocker?:string|null}):LaunchCheck=>
  ({...c,blocker:c.ok?null:(c.blocker??'This step is not complete yet.')});

 return [
 row({group:'Business',severity:'blocking',name:'Business identity',
  ok:known(detail.seller_name)&&identityMissing.length===0,
  detail:identityMissing.length?`Missing: ${identityMissing.join(', ')}`:`${detail.seller_name} · GSTIN ${detail.seller_gstin}`,
  requirement:'Registered business name, GSTIN, address and state code in the seller profile',
  blocker:known(detail.seller_name)
   ?`A GST invoice cannot be issued without ${identityMissing.join(', ')}.`
   :'Seller details are unavailable. Apply migration 059 and reload.',
  action:'Open seller profile',href:'/admin/settings'}),

 row({group:'Business',severity:'blocking',name:'Administrator',
  ok:d.administrators>0,detail:`${d.administrators} assigned`,
  requirement:'At least one owner account with administrator access',
  blocker:'No one can approve pricing, billing or dispatch.',
  action:'Assign an administrator',href:'/admin/settings'}),

 row({group:'Business',severity:'recommended',name:'Customer contact details',
  ok:!!detail.support_email&&!!detail.support_phone,
  detail:detail.support_email&&detail.support_phone?`${detail.support_email} · ${detail.support_phone}`:'Support email and phone not both set',
  requirement:'Support email and phone shown in the storefront header, footer and emails',
  blocker:'Customers cannot reach you from the storefront, and order emails carry no reply contact.',
  action:'Edit storefront contact',href:'/admin/content'}),

 row({group:'Business',severity:'blocking',name:'Approved billing',
  ok:d.billing_approved,detail:'Seller and fee tax policy',
  requirement:'Seller profile and fee tax policy both approved',
  blocker:'Invoices cannot be numbered or issued until the billing policy is approved.',
  action:'Approve billing',href:'/admin/settings'}),

 row({group:'Catalogue',severity:'blocking',name:'Sellable catalogue',
  ok:d.sellable_products>0&&d.products_missing_hsn===0,
  detail:`${d.sellable_products} in stock; ${d.products_missing_hsn} published without HSN`,
  requirement:'At least one published product in stock, and an HSN code on every published product',
  blocker:d.sellable_products===0?'Nothing is sellable: no published product has both stock and a price.'
   :`${d.products_missing_hsn} published product(s) have no HSN code, so their GST cannot be computed.`,
  action:'Open catalogue',href:'/admin/catalogue'}),

 row({group:'Catalogue',severity:'blocking',name:'Pricing',
  ok:known(detail.products_missing_price)?detail.products_missing_price===0:false,
  detail:known(detail.products_missing_price)?`${detail.products_missing_price} published without a price`:'Not available until migration 059 is applied',
  requirement:'A selling price on every published product',
  blocker:known(detail.products_missing_price)
   ?`${detail.products_missing_price} published product(s) have no price, so they cannot be bought.`
   :'Pricing completeness is unavailable. Apply migration 059 and reload.',
  action:'Set prices',href:'/admin/pricing'}),

 row({group:'Catalogue',severity:'recommended',name:'Product photographs',
  ok:known(detail.products_missing_photo)?detail.products_missing_photo===0&&published>0:false,
  detail:known(detail.products_with_photo)
   ?`${detail.products_with_photo} of ${published} published products have a photograph`
   :'Not available until migration 059 is applied',
  requirement:'An approved exact-model photograph on every published product',
  blocker:known(detail.products_missing_photo)
   ?`${detail.products_missing_photo} published product(s) show a placeholder. Customers rarely buy a tool they cannot see.`
   :'Photograph coverage is unavailable. Apply migration 059 and reload.',
  action:'Open photograph intake',href:'/admin/reference-catalogue'}),

 row({group:'Catalogue',severity:'recommended',name:'Product specifications',
  ok:known(detail.products_missing_specs)?detail.products_missing_specs===0&&published>0:false,
  detail:known(detail.products_missing_specs)?`${detail.products_missing_specs} published without specifications`:'Not available until migration 059 is applied',
  requirement:'Verified specifications on every published product',
  blocker:known(detail.products_missing_specs)
   ?`${detail.products_missing_specs} published product(s) list no specifications.`
   :'Specification coverage is unavailable. Apply migration 059 and reload.',
  action:'Edit products',href:'/admin/catalogue'}),

 row({group:'Catalogue',severity:'recommended',name:'Catalogue publication',
  ok:known(detail.reference_published)?(detail.reference_published??0)>0:published>0,
  detail:known(detail.reference_published)
   ?`${detail.reference_published} of ${detail.reference_models} reviewed models are published and sellable`
   :`${published} published products`,
  requirement:'Reviewed model references promoted into published, priced products',
  blocker:'No reviewed model reference has reached the sellable catalogue yet.',
  action:'Open purchase entry',href:'/admin/inventory/receiving'}),

 row({group:'Catalogue',severity:'blocking',name:'Inventory',
  ok:known(detail.products_out_of_stock)?(detail.products_out_of_stock??0)<published||published===0:d.sellable_products>0,
  detail:known(detail.products_out_of_stock)?`${detail.products_out_of_stock} of ${published} published products are out of stock`:`${d.sellable_products} sellable`,
  requirement:'Received stock allocated to published products',
  blocker:'Every published product is out of stock, so no order can be placed.',
  action:'Receive stock',href:'/admin/inventory/receiving'}),

 row({group:'Payments',severity:'blocking',name:'Checkout',
  ok:d.checkout_enabled&&d.destination_guard,detail:'Approved pricing and destination verification',
  requirement:'Checkout enabled with approved pricing and billing-destination verification',
  blocker:'Checkout is off or accepts destinations with no approved GST state mapping.',
  action:'Open commerce settings',href:'/admin/settings'}),

 /* Kept under a provider-neutral name: Cashfree is the selected provider, and this row must not
    report "ready" because Razorpay happens to be configured. */
 row({group:'Payments',severity:'blocking',name:'Prepaid payment provider',
  ok:d.prepaid_enabled&&prepaidAvailable(env),
  detail:provider==='razorpay'
   ?'Configuration only; verify payment capture and webhook separately'
   :`Selected provider: ${provider}. Cashfree sandbox cannot authorize commercial prepaid checkout`,
  requirement:'A configured prepaid provider approved for production, with prepaid orders enabled',
  blocker:`Prepaid checkout is unavailable with the current configuration (selected provider: ${provider}).`,
  action:'Open integrations',href:'/admin/integrations'}),

 row({group:'Payments',severity:'blocking',name:'Cashfree authorization',
  ok:mode==='production',
  detail:mode==='production'?'Production approved and live credentials present'
   :mode==='sandbox'?'Sandbox only. Production stays disabled until PNB verification and merchant approval'
   :'Cashfree checkout disabled',
  requirement:'Live Cashfree credentials plus CASHFREE_PRODUCTION_APPROVED=true after merchant approval',
  blocker:mode==='sandbox'
   ?'Sandbox mode takes no real money. Production stays disabled until PNB bank verification and Cashfree merchant approval are complete.'
   :'Cashfree checkout is switched off (CASHFREE_CHECKOUT_ENABLED is not true).',
  action:'Review merchant status',href:'/admin/merchant'}),

 row({group:'Fulfilment',severity:'blocking',name:'Delivery and GST destinations',
  ok:d.active_zones>0&&d.unmapped_zones===0,
  detail:`${d.active_zones} active, ${d.cod_zones} COD; ${d.unmapped_zones} without state mapping`,
  requirement:'Active delivery pincodes, each mapped to a GST state and state code',
  blocker:d.active_zones===0?'No delivery pincode is active, so no address can be served.'
   :`${d.unmapped_zones} active pincode(s) have no GST state mapping, so their tax cannot be determined.`,
  action:'Open delivery policy',href:'/admin/settings/delivery'}),

 row({group:'Fulfilment',severity:'blocking',name:'Shiprocket',
  ok:env.SHIPROCKET_ENABLED==='true'&&present('SHIPROCKET_EMAIL','SHIPROCKET_PASSWORD','SHIPROCKET_PICKUP_LOCATION','SHIPROCKET_PICKUP_PINCODE')&&d.package_profiles>0,
  detail:`${d.package_profiles} approved profiles; verify provider separately`,
  requirement:'Shiprocket credentials, a pickup location and at least one approved package profile',
  blocker:'Shipments, AWBs and labels cannot be created without Shiprocket credentials and a package profile.',
  action:'Open fulfilment',href:'/admin/fulfillment'}),

 row({group:'Operations',severity:'recommended',name:'Employee access',
  ok:known(detail.staff_accounts)?(detail.staff_accounts??0)>0:false,
  detail:known(detail.staff_accounts)?`${detail.staff_accounts} active staff account(s)`:'Not available until migration 059 is applied',
  requirement:'At least one packer/mover account with restricted operational permissions',
  blocker:'No staff account exists, so packing and dispatch must be done from the owner account.',
  action:'Manage employees',href:'/admin/employees'}),

 row({group:'Operations',severity:'blocking',name:'Brevo owner notifications',
  ok:env.EMAIL_PROVIDER==='brevo'&&env.OWNER_NOTIFICATIONS_ENABLED==='true'&&present('BREVO_API_KEY','NOTIFICATION_FROM','OWNER_NOTIFICATION_EMAIL'),
  detail:'Configuration only; send and receive a test email',
  requirement:'BREVO_API_KEY, NOTIFICATION_FROM and OWNER_NOTIFICATION_EMAIL with owner notifications enabled',
  blocker:'Order, payment and low-stock alerts cannot be delivered.',
  action:'Open owner alerts',href:'/admin/owner'}),

 row({group:'Operations',severity:'blocking',name:'Automatic billing and fulfillment',
  ok:d.automation_enabled&&d.auto_invoice&&d.auto_shipment,detail:'Saved processing policies',
  requirement:'Automation enabled with automatic invoicing and shipment policies saved',
  blocker:'Invoices and shipments will have to be raised by hand for every order.',
  action:'Open automation',href:'/admin/automation'}),

 row({group:'Operations',severity:'blocking',name:'Worker heartbeat',
  ok:Number.isFinite(workerAge)&&workerAge>=0&&workerAge<180000&&d.last_worker_status==='done',
  detail:d.last_worker_finished??'No successful cycle recorded',
  requirement:'The scheduled worker completing a cycle within the last three minutes',
  blocker:'Queued invoices, shipments and notifications are not being processed.',
  action:'Open automation',href:'/admin/automation'}),

 row({group:'Operations',severity:'recommended',name:'Media storage',
  ok:d.media_bucket,detail:'Catalogue bucket exists; upload verification separate',
  requirement:'A catalogue-media storage bucket',
  blocker:'Product photographs cannot be stored.',
  action:'Open content',href:'/admin/content'}),

 row({group:'Operations',severity:'recommended',name:'Printing',
  ok:env.PRINT_AGENT_ENABLED==='true'&&present('PRINT_AGENT_TOKEN'),
  detail:`${d.print_jobs_waiting} waiting; hardware test required`,
  requirement:'Print agent enabled with PRINT_AGENT_TOKEN set, and a tested printer',
  blocker:'Invoices and 4x6 shipping labels cannot be sent to the printer automatically.',
  action:'Open operations',href:'/admin/operations'}),

 row({group:'Operations',severity:'blocking',name:'Database migrations',
  ok:known(detail.schema_version)?detail.schema_version===EXPECTED_MIGRATIONS:false,
  detail:known(detail.schema_version)?`${detail.schema_version} of ${EXPECTED_MIGRATIONS} applied`:'Migration bookkeeping unavailable',
  requirement:`All ${EXPECTED_MIGRATIONS} migrations applied with npm run db:migrate`,
  blocker:known(detail.schema_version)
   ?`The database is at migration ${detail.schema_version} but the code expects ${EXPECTED_MIGRATIONS}. Run npm run db:migrate.`
   :'Migration history could not be read. Run npm run db:migrate and reload.',
  action:'How to migrate',href:'/admin/settings'}),

 row({group:'Operations',severity:'blocking',name:'Review queue',
  ok:d.jobs_review+d.owner_alerts_review===0,
  detail:`${d.jobs_review} processing and ${d.owner_alerts_review} notification exceptions`,
  requirement:'No processing or notification exception awaiting review',
  blocker:`${d.jobs_review+d.owner_alerts_review} item(s) are stuck and need a decision.`,
  action:'Open action centre',href:'/admin/automation'}),
 ];
}

export type LaunchSummary={total:number;ready:number;blocking:string[];recommended:string[];percent:number;canLaunch:boolean};

/* The roll-up the owner sees first. canLaunch is about taking real money: it ignores the
   recommended rows, so an owner is never told they cannot open because a photograph is missing. */
export function launchSummary(checks:LaunchCheck[]):LaunchSummary{
 const ready=checks.filter(c=>c.ok).length;
 const blocking=checks.filter(c=>!c.ok&&c.severity==='blocking').map(c=>c.name);
 const recommended=checks.filter(c=>!c.ok&&c.severity==='recommended').map(c=>c.name);
 return {
  total:checks.length,ready,blocking,recommended,
  percent:checks.length?Math.round((ready/checks.length)*100):0,
  canLaunch:blocking.length===0,
 };
}
