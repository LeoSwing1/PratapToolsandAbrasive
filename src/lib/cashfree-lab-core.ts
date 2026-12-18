// Pure guard and parser shared by the owner sandbox routes and tests. No commerce mutations.
import {cashfreeCustomerCheckoutAvailable} from './cashfree-checkout-core.ts';
export type LabEnv=Record<string,string|undefined>;
export function sandboxLabEnabled(env:LabEnv=process.env){return env.NODE_ENV==='development'&&!env.VERCEL_ENV&&env.PT_PRIVATE_PREVIEW!=='true'&&env.CASHFREE_SANDBOX_OPERATIONS_ENABLED==='true'&&/^TEST[A-Za-z0-9_-]+$/.test(env.CASHFREE_SANDBOX_CLIENT_ID?.trim()??'')&&!!env.CASHFREE_SANDBOX_CLIENT_SECRET?.trim()&&env.CASHFREE_SANDBOX_CLIENT_SECRET.trim()!=='0000000000';}
/* Cashfree is the only prepaid provider. Razorpay was removed in Master 37; this is kept as a
   function rather than a constant so existing callers and health checks read unchanged. */
export function selectedPrepaidProvider(_env:LabEnv=process.env){return 'cashfree';}
/* True only when a real customer may be offered a prepaid payment: approved Cashfree
   production credentials. A sandbox environment is an owner test and never qualifies. */
export function prepaidAvailable(env:LabEnv=process.env){return cashfreeCustomerCheckoutAvailable(env);}
export function runFromCashfreeId(id:unknown){if(typeof id!=='string'||!/^pttest_[a-f0-9]{32}$/.test(id))return null;const s=id.slice(7);return `${s.slice(0,8)}-${s.slice(8,12)}-${s.slice(12,16)}-${s.slice(16,20)}-${s.slice(20)}`;}
export function sandboxWebhookRun(body:unknown){if(!body||typeof body!=='object')return null;const b=body as {type?:unknown;data?:{order?:{order_id?:unknown};payment?:{payment_status?:unknown}}};return b.type==='PAYMENT_SUCCESS_WEBHOOK'&&b.data?.payment?.payment_status==='SUCCESS'?runFromCashfreeId(b.data?.order?.order_id):null;}
