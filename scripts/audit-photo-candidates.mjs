// Verify private evidence only. Never publish or treat a candidate as owner approval.
import {readFileSync} from 'node:fs';
import {join,basename,extname} from 'node:path';
import {createHash} from 'node:crypto';
import {csvRows} from '../src/lib/catalogue-import.ts';
function rows(file){
 const text=readFileSync(file,'utf8');
 const headers=text.replace(/^\uFEFF/,'').split(/\r?\n/,1)[0].split(',');
 return csvRows(text,headers).map(r=>Object.fromEntries(headers.map((h,i)=>[h,r[i]])));
}
const root='private-catalogue';
const models=rows(join(root,'PHOTO_COVERAGE_MASTER27.csv'));
const known=new Map(models.map(r=>[r.candidate_key,r]));
const found=new Map(),bad=[];
for(const folder of ['review-photo-candidates','unverified-price-sheet-images','photo-review-38']){
 for(const row of rows(join(root,folder,'SOURCE_MANIFEST.csv'))){
  const name=row.filename||row.file;
  const model=known.get(row.candidate_key);
  try{
   if(!model||model.sku!==row.sku||!name||basename(name)!==name||!['.jpg','.png','.webp'].includes(extname(name))||
      name!==row.sku+extname(name)||found.has(row.candidate_key))throw Error('Invalid model, filename or duplicate candidate');
   const bytes=readFileSync(join(root,folder,name));
   if(createHash('sha256').update(bytes).digest('hex')!==row.sha256)throw Error('Checksum mismatch');
   found.set(row.candidate_key,folder);
  }catch(e){bad.push(row.candidate_key+': '+e.message);}
 }
}
const counts={};
for(const row of models){
 const a=counts[row.brand]??={total:0,candidates:0,missing:0};a.total++;
 if(found.has(row.candidate_key))a.candidates++;else a.missing++;
}
console.table(counts);
console.log(`${found.size}/${models.length} local candidate files verified for integrity; ${models.length-found.size} missing. No publication or model/rights approval implied.`);
if(bad.length){console.error(bad.join('\n'));process.exitCode=1;}
