import {existsSync,lstatSync,readFileSync,rmSync} from 'node:fs';
import {resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
export function cleanObsolete(root){
 const pkg=JSON.parse(readFileSync(resolve(root,'package.json'),'utf8'));if(pkg.name!=='pratap-tools')throw Error('Not a NEW PRATAP TOOL & ABRASIVE project');
 const targets=['src/app/demo','src/lib/demo.ts','public/demo','src/lib/preview-data.ts','src/lib/preview-cart.ts','src/app/track/carrier-open.tsx','public/preview'];const present=targets.filter(p=>existsSync(resolve(root,p)));
 // Refuse to traverse linked ancestors; remove only known retired paths, not custom business files or credentials.
 for(const p of [...present,...(present.length&&existsSync(resolve(root,'.next'))?['.next']:[])]){let path=root;for(const part of p.split('/')){path=resolve(path,part);if(lstatSync(path).isSymbolicLink())throw Error('Refusing linked obsolete path: '+p)}}
 for(const p of present)rmSync(resolve(root,p),{recursive:true,force:true});if(present.length)rmSync(resolve(root,'.next'),{recursive:true,force:true});return present;
}
if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)){const removed=cleanObsolete(process.cwd());if(removed.length)console.log('Removed obsolete routes/assets and Next cache:',removed.join(', '));}
