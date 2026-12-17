import {cashfreeSandbox} from '../src/lib/cashfree-sandbox.ts';
import {randomUUID} from 'node:crypto';
import {writeFileSync} from 'node:fs';
const [command,run,rawAmount,phone]=process.argv.slice(2).filter(x=>x!=='--confirm-sandbox');
if(command==='new-id'){console.log(randomUUID());process.exit(0);}
if(!process.argv.includes('--confirm-sandbox'))throw Error('Explicit --confirm-sandbox required. No live transactions are supported.');
const api=cashfreeSandbox();
const amount=Number(rawAmount);
try{
 if(command==='settlement'){const r=await api.settlement(run,rawAmount);console.log(JSON.stringify(r,null,2));console.log('Sandbox report only. No bank or finance record was changed.');}
 else if(command==='inspect'){console.log(await api.inspect(run,amount));}
 else if(command==='refund'){console.log(await api.refund(run,amount));console.log('Refund response is sandbox evidence only.');}
 else if(command==='create'||command==='resume'){
 const r=command==='create'?await api.create(run,amount,phone):await api.resume(run,amount);
 console.log('Sandbox order:',r.orderId,'status:',r.status);
 // Generate a local, one-attempt launcher, never print a payment session or store it in the application database.
 if(r.paymentSession){const session=JSON.stringify(r.paymentSession);const html=`<!doctype html><meta charset="utf-8"><meta name="robots" content="noindex,nofollow"><title>NEW PRATAP TOOL & ABRASIVE Cashfree sandbox</title><h1>Cashfree sandbox only</h1><p>No live order or real payment. Use official sandbox payment instruments.</p><button id="pay">Open sandbox checkout</button><p id="status" role="status"></p><script src="https://sdk.cashfree.com/js/v3/cashfree.js"></script><script>document.getElementById('pay').onclick=async()=>{try{const c=Cashfree({mode:'sandbox'});await c.checkout({paymentSessionId:${session},redirectTarget:'_modal'});document.getElementById('status').textContent='Checkout returned. Verify via the CLI; browser success is not payment evidence.'}catch{document.getElementById('status').textContent='Checkout unavailable; check Cashfree sandbox domain configuration.'}}</script>`;writeFileSync('cashfree-sandbox-launcher.html',html,{mode:0o600});console.log('Local ignored launcher created: cashfree-sandbox-launcher.html. Serve it on an authorized sandbox domain if Cashfree rejects file://. Delete after testing.');}
 }else throw Error('Commands: new-id, create UUID PAISE TEST_PHONE, resume UUID PAISE, inspect UUID PAISE, refund UUID PAISE, settlement SETTLEMENT_ID [CURSOR]');
}catch(e){console.error(e.message);process.exitCode=1;}
