import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {prepaidAvailable,selectedPrepaidProvider} from '../src/lib/cashfree-lab-core.ts';
import {launchChecks} from '../src/lib/launch-core.ts';
const razor={RAZORPAY_KEY_ID:'rzp_test_example',RAZORPAY_KEY_SECRET:'example',RAZORPAY_WEBHOOK_SECRET:'example'};
test('Razorpay is removed, so no environment selects it and legacy credentials authorize nothing',()=>{
 for(const e of [{...razor,CHECKOUT_PREPAID_PROVIDER:'cashfree'},{...razor,CASHFREE_SANDBOX_CLIENT_ID:'TESTexample'},{...razor,CHECKOUT_PREPAID_PROVIDER:'unknown'}])assert.equal(prepaidAvailable(e),false);
 assert.equal(prepaidAvailable({...razor,CHECKOUT_PREPAID_PROVIDER:'razorpay'}),false);
 assert.equal(selectedPrepaidProvider({...razor,CHECKOUT_PREPAID_PROVIDER:'razorpay'}),'cashfree','Cashfree is the only provider this platform contains');
 assert.equal(selectedPrepaidProvider({CASHFREE_SANDBOX_CLIENT_ID:'TESTexample'}),'cashfree');
});
test('launch page and terminal activation share checkout provider gate',()=>{
 for(const path of ['src/app/admin/launch/page.tsx','scripts/activate-commerce.mjs'])assert.match(readFileSync(path,'utf8'),/prepaid&&!prepaidAvailable\(/);
 assert.equal(launchChecks({prepaid_enabled:true},{...razor,CHECKOUT_PREPAID_PROVIDER:'cashfree'}).find(x=>x.name==='Prepaid payment provider').ok,false);
});
test('fresh install includes exact bulk draft migration and preflight covers recent tables',()=>{
 assert.ok(readFileSync('supabase/FRESH_INSTALL.sql','utf8').includes(readFileSync('supabase/migrations/053_bulk_handover_drafts.sql','utf8').replace(/^begin;\s*|\s*commit;\s*$/g,'').trim()));
 for(const name of ['catalogue_references','employee_invitations','cashfree_sandbox_runs','shiprocket_cod_remittance_evidence'])assert.ok(readFileSync('scripts/preflight.mjs','utf8').includes(name));
});
