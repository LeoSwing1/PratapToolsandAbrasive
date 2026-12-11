const day=/^\d{4}-\d{2}-\d{2}$/;
function validDay(s:string){if(!day.test(s))return false;const d=new Date(s+'T00:00:00Z');return Number.isFinite(d.valueOf())&&d.toISOString().slice(0,10)===s;}
export function financePeriod(from:string,to:string){if(!validDay(from)||!validDay(to)||Date.parse(to)<Date.parse(from)||Date.parse(to)-Date.parse(from)>365*86400000)throw Error('Use a valid date range of up to 366 calendar days');return {from,to};}
export function exactRupees(value:string){if(!/^\d{1,30}$/.test(value))throw Error('Invalid ledger amount');const p=BigInt(value);return (p/100n).toString()+'.'+(p%100n).toString().padStart(2,'0');}
