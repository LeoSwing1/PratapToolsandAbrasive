import {prepaidAvailable,selectedPrepaidProvider} from './cashfree-lab-core.ts';
export type LaunchData={administrators:number;published_products:number;sellable_products:number;products_missing_hsn:number;active_zones:number;cod_zones:number;unmapped_zones:number;checkout_enabled:boolean;prepaid_enabled:boolean;destination_guard:boolean;billing_approved:boolean;automation_enabled:boolean;auto_invoice:boolean;auto_shipment:boolean;package_profiles:number;last_worker_finished:string|null;last_worker_status:string|null;jobs_review:number;owner_alerts_review:number;print_jobs_waiting:number;media_bucket:boolean};
export function launchChecks(d:LaunchData,env:Record<string,string|undefined>,now=Date.now()){
 const present=(...keys:string[])=>keys.every(k=>!!env[k]?.trim());
 const workerAge=d.last_worker_finished?now-Date.parse(d.last_worker_finished):Infinity;
 return [
 {name:'Administrator',ok:d.administrators>0,detail:`${d.administrators} assigned`,href:'/admin/settings'},
 {name:'Sellable catalogue',ok:d.sellable_products>0&&d.products_missing_hsn===0,detail:`${d.sellable_products} in stock; ${d.products_missing_hsn} published without HSN`,href:'/admin/catalogue'},
 {name:'Delivery and GST destinations',ok:d.active_zones>0&&d.unmapped_zones===0,detail:`${d.active_zones} active, ${d.cod_zones} COD; ${d.unmapped_zones} without state mapping`,href:'/admin/settings/delivery'},
 {name:'Approved billing',ok:d.billing_approved,detail:'Seller and fee tax policy',href:'/admin/settings'},
 {name:'Checkout',ok:d.checkout_enabled&&d.destination_guard,detail:'Approved pricing and destination verification',href:'/admin/settings'},
 {name:'Razorpay',ok:d.prepaid_enabled&&prepaidAvailable(env),detail:selectedPrepaidProvider(env)==='razorpay'?'Configuration only; verify payment capture and webhook separately':'Razorpay not selected; Cashfree sandbox cannot authorize commercial prepaid checkout',href:'/admin/integrations'},
 {name:'Shiprocket',ok:env.SHIPROCKET_ENABLED==='true'&&present('SHIPROCKET_EMAIL','SHIPROCKET_PASSWORD','SHIPROCKET_PICKUP_LOCATION','SHIPROCKET_PICKUP_PINCODE')&&d.package_profiles>0,detail:`${d.package_profiles} approved profiles; verify provider separately`,href:'/admin/fulfillment'},
 {name:'Brevo owner notifications',ok:env.EMAIL_PROVIDER==='brevo'&&env.OWNER_NOTIFICATIONS_ENABLED==='true'&&present('BREVO_API_KEY','NOTIFICATION_FROM','OWNER_NOTIFICATION_EMAIL'),detail:'Configuration only; send and receive a test email',href:'/admin/owner'},
 {name:'Automatic billing and fulfillment',ok:d.automation_enabled&&d.auto_invoice&&d.auto_shipment,detail:'Saved processing policies',href:'/admin/automation'},
 {name:'Worker heartbeat',ok:Number.isFinite(workerAge)&&workerAge>=0&&workerAge<180000&&d.last_worker_status==='done',detail:d.last_worker_finished??'No successful cycle recorded',href:'/admin/automation'},
 {name:'Media storage',ok:d.media_bucket,detail:'Catalogue bucket exists; upload verification separate',href:'/admin/content'},
 {name:'Printing',ok:env.PRINT_AGENT_ENABLED==='true'&&present('PRINT_AGENT_TOKEN'),detail:`${d.print_jobs_waiting} waiting; hardware test required`,href:'/admin/operations'},
 {name:'Review queue',ok:d.jobs_review+d.owner_alerts_review===0,detail:`${d.jobs_review} processing and ${d.owner_alerts_review} notification exceptions`,href:'/admin/automation'}
 ];
}
