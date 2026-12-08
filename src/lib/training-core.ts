import type {TestActor,TestAction,TestState} from './workflow-test-core';
export const trainingSteps: {actor:TestActor;action:TestAction;label:string}[]=[{actor:'customer',action:'order',label:'Place test order'},{actor:'worker',action:'payment',label:'Simulate prepaid capture'},{actor:'packer',action:'measure',label:'Measure test parcel'},{actor:'worker',action:'automate',label:'Simulate invoice, AWB and alerts'},{actor:'dispatch',action:'print',label:'Acknowledge simulated print'},{actor:'packer',action:'pack',label:'Confirm packing'},{actor:'worker',action:'pickup',label:'Simulate pickup and manifest'},{actor:'dispatch',action:'handover',label:'Record test handover'},{actor:'worker',action:'deliver',label:'Simulate delivery'},{actor:'stock',action:'stock-request',label:'Request +3 stock units'},{actor:'owner',action:'stock-approve',label:'Approve stock adjustment'}];
export function eligibleSteps(s:TestState,role:'owner'|'operations'|'packer'|'dispatch'|'stock'){
 const allowed:Record<TestAction,boolean>={order:!s.ordered&&s.stock>=2,payment:s.ordered&&s.method==='prepaid'&&!s.paid,measure:s.confirmed&&!s.measured&&!s.awb,automate:s.confirmed&&s.measured&&!s.invoice&&!s.awb,print:!!s.invoice&&!!s.awb&&!s.printed,pack:s.printed&&!s.packed,pickup:s.packed&&!s.pickup,handover:s.packed&&!!s.pickup&&!!s.manifest&&!s.handed,deliver:s.handed&&!s.delivered,'stock-request':!s.stockRequest&&!s.events.some(e=>e.includes('Test stock approval')),'stock-approve':s.stockRequest};
 return trainingSteps.filter(x=>(role==='owner'?['owner','customer','worker'].includes(x.actor):role==='operations'?['packer','dispatch','stock'].includes(x.actor):x.actor===role)&&allowed[x.action]);
}
export function trainingView(s:TestState,role:'owner'|'operations'|'packer'|'dispatch'|'stock'){
 if(role==='operations')return {stock:s.stock,stockRequest:s.stockRequest,method:s.method,confirmed:s.confirmed,measured:s.measured,awb:s.awb,invoice:s.invoice,printed:s.printed,packed:s.packed,pickup:s.pickup,manifest:s.manifest,handed:s.handed,delivered:s.delivered};
 if(role==='stock')return {stock:s.stock,stockRequest:s.stockRequest};
 if(role==='packer')return {confirmed:s.confirmed,measured:s.measured,awb:s.awb,invoiceReady:!!s.invoice,printed:s.printed,packed:s.packed};
 if(role==='dispatch')return {method:s.method,awb:s.awb,invoice:s.invoice,printed:s.printed,packed:s.packed,pickup:s.pickup,manifest:s.manifest,handed:s.handed,delivered:s.delivered};
 return s;
}

export function labelTrainingDocuments(s:TestState,action:TestAction,id:string):TestState{const suffix=id.slice(0,8).toUpperCase();if(action==='automate')return {...s,invoice:'TEST-INV-'+suffix,awb:'TEST-AWB-0000000000-'+suffix};if(action==='pickup')return {...s,pickup:'TEST-PICKUP-'+suffix,manifest:'TEST-MANIFEST-'+suffix};return s;}
