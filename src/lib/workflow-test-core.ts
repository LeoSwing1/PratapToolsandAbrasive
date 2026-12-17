// Isolated deterministic simulation. No DB, fetch, env lookup, provider SDK or printer calls.
export const DUMMY_PROVIDER='0000000000';
export type TestActor='customer'|'worker'|'packer'|'dispatch'|'stock'|'owner';
export type TestAction='order'|'payment'|'measure'|'automate'|'print'|'pack'|'pickup'|'handover'|'deliver'|'stock-request'|'stock-approve';
export type TestState={method:'cod'|'prepaid';ordered:boolean;confirmed:boolean;paid:boolean;measured:boolean;invoice:string|null;awb:string|null;printed:boolean;packed:boolean;pickup:string|null;manifest:string|null;handed:boolean;delivered:boolean;stock:number;stockRequest:boolean;events:string[]};
export function newTest(method:'cod'|'prepaid'):TestState{return {method,ordered:false,confirmed:false,paid:false,measured:false,invoice:null,awb:null,printed:false,packed:false,pickup:null,manifest:null,handed:false,delivered:false,stock:10,stockRequest:false,events:[]};}
const actors:Record<TestAction,TestActor>={order:'customer',payment:'worker',measure:'packer',automate:'worker',print:'dispatch',pack:'packer',pickup:'worker',handover:'dispatch',deliver:'worker','stock-request':'stock','stock-approve':'owner'};
export function advanceTest(s:TestState,actor:TestActor,action:TestAction,credential:string,scan?:string):TestState{
 if(credential!==DUMMY_PROVIDER||actors[action]!==actor)throw Error('Test credential or role mismatch');
 const next={...s,events:[...s.events]};let message='';const require=(ok:unknown)=>{if(!ok)throw Error('Complete required preceding step first');};
 switch(action){
 case 'order':require(!s.ordered&&s.stock>=2);next.ordered=true;next.stock-=2;next.confirmed=s.method==='cod';message='TEST order received; 2 units reserved';break;
 case 'payment':require(s.ordered&&s.method==='prepaid'&&!s.paid);next.paid=true;next.confirmed=true;message='Simulated payment capture; no funds transferred';break;
 case 'measure':require(s.confirmed&&!s.measured&&!s.awb);next.measured=true;message='Test measured package: 1.2 kg / 30 × 20 × 12 cm';break;
 case 'automate':require(s.confirmed&&s.measured&&!s.invoice&&!s.awb);next.invoice='TEST-INV-0001';next.awb='TEST-AWB-0000000000';message='Test invoice, AWB and label prepared; email / WhatsApp and print jobs simulated';break;
 case 'print':require(s.invoice&&s.awb&&!s.printed);next.printed=true;message='Test print acknowledgement; no physical printer contacted';break;
 case 'pack':require(s.printed&&!s.packed&&scan===s.awb);next.packed=true;message='Test packing confirmed; pickup queued';break;
 case 'pickup':require(s.packed&&!s.pickup);next.pickup='TEST-PICKUP-001';next.manifest='TEST-MANIFEST-001';message='Simulated courier pickup and manifest accepted';break;
 case 'handover':require(s.packed&&s.pickup&&s.manifest&&!s.handed&&scan===s.awb);next.handed=true;message='Test physical handover; not marked delivered';break;
 case 'deliver':require(s.handed&&!s.delivered);next.delivered=true;message='Simulated delivery update; no financial settlement';break;
 case 'stock-request':require(!s.stockRequest&&!s.events.some(e=>e.includes('Test stock approval')));next.stockRequest=true;message='Test stock request: +3 units pending owner';break;
 case 'stock-approve':require(s.stockRequest);next.stockRequest=false;next.stock+=3;message='Test stock approval: +3 units';break;
 }
 next.events.push(message);return next;
}
export function testDocument(s:TestState){if(!s.invoice||!s.awb)throw Error('Generate test documents first');return ['TEST ONLY - NOT A TAX INVOICE OR SHIPPING LABEL','DO NOT SHIP OR COLLECT PAYMENT','NEW PRATAP TOOL & ABRASIVE - workflow simulation',s.invoice,s.awb,'Recipient: Synthetic Test Customer','Address: Fictional test destination - not deliverable','Phone: 0000000000','Item: TEST-SKU / Tool fixture / Qty 2','Test subtotal: INR 1000.00','Test delivery: INR 50.00','Test total: INR 1050.00',s.method==='cod'?'Simulated COD: INR 1050.00':'Simulated prepaid: INR 0.00 to collect','Pickup: '+(s.pickup??'Not yet simulated')];}
