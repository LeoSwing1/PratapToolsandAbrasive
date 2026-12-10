// Configuration checks only: no secrets returned, no provider calls, no business approvals inferred.
export type Env=Record<string,string|undefined>;
export type AutomationPolicy={enabled:boolean;auto_invoice:boolean;auto_shipment:boolean;auto_label:boolean;auto_tracking:boolean};
export type AutomationBusiness={billing_approved:boolean;package_profiles:number;checkout_enabled:boolean};
type EnvironmentGate={flag:string;label:string;missing:string[];enabled:boolean};
const email=(v:string)=>/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v);
export function automationPrerequisites(env:Env){
 const value=(k:string)=>env[k]?.trim()??'';
 const required=(...keys:string[])=>keys.filter(k=>!value(k)||value(k)==='0000000000');
 const bad=(key:string,ok:boolean)=>ok?[]:[key];
 const mailProvider=value('EMAIL_PROVIDER').toLowerCase()||'resend';
 const mail=[...bad('EMAIL_PROVIDER (brevo or resend)',['brevo','resend'].includes(mailProvider)),...required(mailProvider==='brevo'?'BREVO_API_KEY':'RESEND_API_KEY'),...bad('NOTIFICATION_FROM',email(value('NOTIFICATION_FROM')))];
 const owner=[...mail,...bad('OWNER_NOTIFICATION_EMAIL',email(value('OWNER_NOTIFICATION_EMAIL')))];
 const razor=required('RAZORPAY_KEY_ID','RAZORPAY_KEY_SECRET');
 const ship=[...required('SHIPROCKET_EMAIL','SHIPROCKET_PASSWORD','SHIPROCKET_PICKUP_LOCATION'),...bad('SHIPROCKET_PICKUP_PINCODE',/^[1-9]\d{5}$/.test(value('SHIPROCKET_PICKUP_PINCODE')))];
 const meta=[...required('WHATSAPP_ACCESS_TOKEN'),...bad('WHATSAPP_GRAPH_VERSION',/^v\d{1,3}\.\d$/.test(value('WHATSAPP_GRAPH_VERSION'))),...bad('WHATSAPP_PHONE_NUMBER_ID',/^\d{5,30}$/.test(value('WHATSAPP_PHONE_NUMBER_ID'))&&value('WHATSAPP_PHONE_NUMBER_ID')!=='0000000000'),...bad('WHATSAPP_TEMPLATE_LANGUAGE',/^[a-z]{2,3}(_[A-Z]{2})?$/.test(value('WHATSAPP_TEMPLATE_LANGUAGE')))];
 const ownerMeta=[...meta,...bad('OWNER_WHATSAPP_CONSENT=true',value('OWNER_WHATSAPP_CONSENT')==='true'),...bad('OWNER_WHATSAPP_NUMBER',/^[1-9]\d{7,14}$/.test(value('OWNER_WHATSAPP_NUMBER'))),...bad('WHATSAPP_ORDER_TEMPLATE',/^[a-z0-9_]{1,100}$/.test(value('WHATSAPP_ORDER_TEMPLATE')))];
 const customerMeta=[...meta,...bad('CUSTOMER_WHATSAPP_TEMPLATE',/^[a-z0-9_]{1,100}$/.test(value('CUSTOMER_WHATSAPP_TEMPLATE')))];
 const warehouse=[...ship,...required('RETURN_WAREHOUSE_NAME','RETURN_WAREHOUSE_ADDRESS','RETURN_WAREHOUSE_CITY','RETURN_WAREHOUSE_STATE'),...bad('RETURN_WAREHOUSE_PINCODE',/^[1-9]\d{5}$/.test(value('RETURN_WAREHOUSE_PINCODE'))),...bad('RETURN_WAREHOUSE_PHONE',/^\d{10}$/.test(value('RETURN_WAREHOUSE_PHONE'))),...bad('RETURN_WAREHOUSE_EMAIL',email(value('RETURN_WAREHOUSE_EMAIL')))];
 let https=false;try{const u=new URL(value('APP_ORIGIN'));https=u.protocol==='https:'&&u.origin===value('APP_ORIGIN')&&!u.username&&!u.password;}catch{}
 const gate=(flag:string,label:string,missing:string[]):EnvironmentGate=>({flag,label,missing:[...new Set(missing)],enabled:value(flag)==='true'});
 const gates=[gate('NOTIFICATIONS_ENABLED','Customer email and tracking updates',mail),gate('OWNER_NOTIFICATIONS_ENABLED','Owner notifications',owner),gate('CUSTOMER_INVOICE_EMAILS','Customer invoice email',mail),gate('OWNER_INVOICE_ATTACHMENTS','Owner invoice attachments',owner),gate('OWNER_DAILY_REPORT_ENABLED','Owner daily report',owner),gate('OWNER_INVENTORY_HOURLY_ENABLED','Hourly active-SKU inventory reminders',owner),gate('SHIPROCKET_ENABLED','Courier integration',ship),gate('AUTO_PICKUP_ENABLED','Automatic pickup / manifest',ship),gate('FINANCE_SYNC_ENABLED','Payment ledger reconciliation',razor),gate('REFUNDS_ENABLED','Approved prepaid refunds',razor),gate('REVERSE_SHIPPING_ENABLED','Approved reverse shipments',warehouse),gate('CART_REMINDERS_ENABLED','Consented cart recovery',[...mail,...bad('APP_ORIGIN (public HTTPS)',https)]),gate('WHATSAPP_ENABLED','Owner WhatsApp',ownerMeta),gate('CUSTOMER_WHATSAPP_ENABLED','Customer WhatsApp',customerMeta),gate('PRINT_AGENT_ENABLED','Physical printing',bad('PRINT_AGENT_TOKEN (>=32 characters)',value('PRINT_AGENT_TOKEN').length>=32)),gate('CHECKOUT_REQUIRE_LIVE_SERVICEABILITY','Live checkout courier verification',ship)];
 return {gates,razor,ship};
}
// Reports the saved policy and the prerequisite gaps independently. Ready means configured, not tested.
export function automationReadiness(env:Env,policy:AutomationPolicy,business:AutomationBusiness){
 const {gates,razor,ship}=automationPrerequisites(env);
 const parent:Record<string,string>={CUSTOMER_INVOICE_EMAILS:'NOTIFICATIONS_ENABLED',OWNER_INVOICE_ATTACHMENTS:'OWNER_NOTIFICATIONS_ENABLED',OWNER_DAILY_REPORT_ENABLED:'OWNER_NOTIFICATIONS_ENABLED',AUTO_PICKUP_ENABLED:'SHIPROCKET_ENABLED',REVERSE_SHIPPING_ENABLED:'SHIPROCKET_ENABLED',CHECKOUT_REQUIRE_LIVE_SERVICEABILITY:'SHIPROCKET_ENABLED'};
 const configured=gates.map(g=>{const dependency=parent[g.flag];const missing=[...g.missing,...(dependency&&env[dependency]!=='true'?['Enable '+dependency]:[])];if(g.flag==='AUTO_PICKUP_ENABLED'&&!policy.enabled)missing.push('Enable automation policies');return {name:g.label,state:missing.length?'Blocked by prerequisites':g.enabled?'Enabled · unverified':'Ready to enable',detail:missing.length?missing.join(', '):g.flag+'='+String(g.enabled),href:'/admin/integrations'};});
 const check=(name:string,enabled:boolean,missing:string[],href:string)=>({name,state:missing.length?'Blocked by prerequisites':enabled?'Enabled · unverified':'Ready to enable',detail:missing.join(', ')||'Saved business policy and configuration',href});
 const shipping=[...ship,...(env.SHIPROCKET_ENABLED==='true'?[]:['Enable SHIPROCKET_ENABLED']),...(business.package_profiles>0?[]:['Approved measured package profiles'])];
 return [...configured,check('Automatic GST billing',policy.enabled&&policy.auto_invoice,business.billing_approved?[]:['Approve seller and fee GST policies'],'/admin/settings'),check('Courier selection and shipment creation',policy.enabled&&policy.auto_shipment,shipping,'/admin/fulfillment'),check('AWB and label processing',policy.enabled&&policy.auto_shipment&&policy.auto_label,shipping,'/admin/automation'),check('Shipment tracking',policy.enabled&&policy.auto_tracking,[...ship,...(env.SHIPROCKET_ENABLED==='true'?[]:['Enable SHIPROCKET_ENABLED'])],'/admin/integrations'),check('Payment recovery',true,razor,'/admin/integrations'),check('Bank matching and settlement allocation',true,[],'/admin/bank'),check('Credit note drafts',true,[],'/admin/credit-notes')];
}
