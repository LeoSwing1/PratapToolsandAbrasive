import {parseEnv} from 'node:util';
// Update only selected feature switches. Refuse ambiguous or multiline interpretations.
export function updateAutomationFlags(raw,keys){
 const before=parseEnv(raw);let next=raw;
 const allowed=new Set(keys);
 if(allowed.size!==keys.length||keys.some(key=>!/^([A-Z][A-Z0-9_]*_ENABLED|OWNER_INVOICE_ATTACHMENTS|CUSTOMER_INVOICE_EMAILS|CHECKOUT_REQUIRE_LIVE_SERVICEABILITY)$/.test(key)))throw Error('Invalid activation switch');
 for(const key of keys){
  const pattern=new RegExp('^([ \\t]*(?:export[ \\t]+)?'+key+'[ \\t]*=)[^\\r\\n]*$','gm');
  const rows=[...next.matchAll(pattern)];if(rows.length>1)throw Error('Duplicate '+key+' in .env.local; no changes made');
  if(rows.length===1){if(!/^\s*(?:false|true|"false"|"true"|'false'|'true')?\s*(?:#.*)?$/.test(rows[0][0].slice(rows[0][1].length)))throw Error('Unrecognized flag syntax for '+key+'; no changes made');next=next.replace(pattern,'$1true');}
  else {const nl=raw.includes('\r\n')?'\r\n':'\n';next+=(next.endsWith('\n')||!next?'':nl)+key+'=true'+nl;}
 }
 const after=parseEnv(next);
 for(const k of new Set([...Object.keys(before),...Object.keys(after)]))if(allowed.has(k)?after[k]!=='true':before[k]!==after[k])throw Error('Environment parsing changed an unrelated setting; no changes made');
 return next;
}
