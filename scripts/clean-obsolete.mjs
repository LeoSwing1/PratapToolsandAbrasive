import {existsSync,lstatSync,readFileSync,rmSync} from 'node:fs';
import {resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {createHash} from 'node:crypto';
const retired={
  "src/lib/razorpay.ts": "9a868602786023556749976bb61412462f28b5f1278fbbe1987d9065b7a3d4c6",
  "src/lib/whatsapp-core.ts": "c48557c9b5144d7074dc9ce61c0dc914ddf5ab6b7892c1dcb2aaf9b3360a354f",
  "src/app/account/whatsapp/page.tsx": "31bfc667509c74974d977e9aa88b787b90dcbdddf6ceead213c0d20cae4fdadf",
  "src/app/api/payments/verify/route.ts": "c2377fadbe30bb3e22f1b74999db2ce72135f5caf188cbc9657506b2133f3d86",
  "src/app/api/payments/webhook/route.ts": "68aa9015b95c95d9ef8667bcef1a946c613321a7f844036e6a9889aca8999fdd",
  "src/app/admin/cashfree-sandbox/page.tsx": "63b27d071d4f33862472bb177c2686ba572af6785a3cc8567262f1c5b5bac90a"
};
export function cleanObsolete(root){
 const pkg=JSON.parse(readFileSync(resolve(root,'package.json'),'utf8'));if(pkg.name!=='pratap-tools')throw Error('Not a NEW PRATAP TOOL & ABRASIVE project');
 const targets=['src/app/demo','src/lib/demo.ts','public/demo','src/lib/preview-data.ts','src/lib/preview-cart.ts','src/app/track/carrier-open.tsx','public/preview',...Object.keys(retired)];const present=targets.filter(p=>existsSync(resolve(root,p)));
 // Refuse to traverse linked ancestors; remove only known retired paths, not custom business files or credentials.
 for(const p of [...present,...(present.length&&existsSync(resolve(root,'.next'))?['.next']:[])]){let path=root;for(const part of p.split('/')){path=resolve(path,part);if(lstatSync(path).isSymbolicLink())throw Error('Refusing linked obsolete path: '+p)}}
 for(const p of present){
  if(!Object.hasOwn(retired,p))continue;
  const sha=createHash('sha256').update(readFileSync(resolve(root,p),'utf8').replace(/\r\n/g,'\n')).digest('hex');
  if(sha!==retired[p])throw Error('Locally changed retired file. Back it up outside the project before upgrading: '+p);
 }
 for(const p of present)rmSync(resolve(root,p),{recursive:true,force:true});if(present.length)rmSync(resolve(root,'.next'),{recursive:true,force:true});return present;
}
if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)){const removed=cleanObsolete(process.cwd());if(removed.length)console.log('Removed obsolete routes/assets and Next cache:',removed.join(', '));}
