import {admin,db,session} from '../../../lib/db';

import {sandboxLabEnabled} from '../../../lib/cashfree-lab-core';
import SandboxConsole from './sandbox-console';
export default async function LocalPaymentTest(){
 if(!sandboxLabEnabled()||!await admin())return null;
 const uid=(await (await session()).auth.getUser()).data.user?.id;
 if(!uid)return null;
 const runs=await db().from('cashfree_sandbox_runs').select('id,amount_paise,status,verified_payment_id,refund_status,last_webhook_at,created_at').eq('owner_id',uid).order('created_at',{ascending:false}).limit(30);
 return <details className="admin-panel"><summary>Test Cashfree locally</summary>
  <p>Sandbox only. No commercial orders, stock movements, invoices or shipments.</p>
  {runs.error?<p role="alert">Test history unavailable.</p>:<SandboxConsole initial={runs.data??[]}/>}
 </details>
}
