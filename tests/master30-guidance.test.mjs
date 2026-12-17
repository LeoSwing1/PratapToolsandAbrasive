import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,mkdtempSync,mkdirSync,writeFileSync,existsSync,rmSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {referenceVisibilityIssue,selectionIssue,draftFieldIssue} from '../src/lib/form-guidance.ts';
import {cleanObsolete} from '../scripts/clean-obsolete.mjs';
const read=p=>readFileSync(p,'utf8');
const id='12345678-1234-1234-1234-123456789abc';
test('reference publishing guides missing selection and distinct explicit owner confirmation',()=>{
 assert.equal(referenceVisibilityIssue([],'publish','').target,'selection');
 assert.equal(referenceVisibilityIssue([id],'publish','').target,'confirm');
 assert.equal(referenceVisibilityIssue([id],'publish','yes'),null);
 assert.equal(referenceVisibilityIssue([id],'hide',''),null);
 assert.equal(referenceVisibilityIssue([id],'unknown','yes').target,'form');
 assert.equal(referenceVisibilityIssue(['bad-id'],'publish','yes').target,'selection');
 assert.equal(selectionIssue(501).target,'selection');
});
test('draft validation reports exact missing commercial fields and accepts real zero stock without filling or approving it',()=>{
 const fields={brand:'Test',model:'Test model',sku:'TEST',name:'Test only',category:'Tools',brand_id:id,category_id:id,description:'',price:'100.25',gst:'18',hsn:'1234',stock:'0',confirm:'yes'};
 assert.equal(draftFieldIssue(fields),null);
 for(const [key,val] of [['brand','UNCONFIRMED-A'],['brand_id',''],['category_id',''],['price','0'],['gst','101'],['hsn','bad'],['stock','-1'],['confirm','']]){
  assert.equal(draftFieldIssue({...fields,[key]:val}).target,key);
 }
 assert.equal(fields.stock,'0');
});
test('catalogue server actions check authorization and return guided errors before making a visibility mutation',()=>{
 const p=read('src/app/admin/reference-catalogue/page.tsx');
 const start=p.indexOf('async function visibility('),end=p.indexOf('export default async function Page',start),s=p.slice(start,end);
 assert.match(s,/await admin\(\)/);
 assert.ok(s.indexOf('if(issue)return issue')<s.indexOf(".update({visible:show"));
 assert.match(s,/referenceVisibilityIssue\(ids,mode/);
 assert.match(s,/reviewed_by:user.id/);
 assert.doesNotMatch(s,/throw Error/);
 assert.match(p,/action=\{visibility\} referenceVisibility/);
});
test('admin guidance uses native accessible modal, focuses and highlights the control without auto-confirming or discarding input',()=>{
 const s=read('src/app/admin/form-guidance.tsx');
 assert.match(s,/role="alertdialog"/);assert.match(s,/showModal\(\)/);
 assert.match(s,/scrollIntoView/);assert.match(s,/\.focus\(/);assert.match(s,/data-guide-highlight/);
 assert.match(s,/document.addEventListener\('invalid',invalid,true\)/);
 assert.match(s,/new FormData\(el,submitter\)/);assert.match(s,/event.preventDefault\(\)/);
 assert.doesNotMatch(s,/\.checked\s*=\s*true|\.value\s*=\s*['"]yes/);
 assert.match(read('src/app/admin/layout.tsx'),/<FormGuidanceProvider>/);
 assert.match(read('src/app/admin/catalogue/handover/page.tsx'),/action=\{createDraft\} className="admin-form" commercialDraft/);
 assert.match(read('src/app/admin/reference-catalogue/bulk-images.tsx'),/target:confirmInput.current/);
});
test('reference shelf has dedicated readable header and balanced responsive homepage grid',()=>{
 const s=read('src/app/reference-catalogue.css');
 assert.match(s,/\.pt-store \.pt-reference-integrated>header\{background:#fff;color:#112842/);
 assert.match(s,/data-home=true\] .pt-reference-grid\{grid-template-columns:repeat\(4,minmax\(0,1fr\)\)/);
 assert.match(read('src/app/reference-preview.tsx'),/data-home=\{home\}/);
});
test('upgrade cleanup removes all retired Claude preview files while preserving user data, credentials, and legitimate reference browsing',()=>{
 const temp=mkdtempSync(join(tmpdir(),'pt30-clean-'));try{
 for(const d of ['src/lib','src/app/track','public/preview','public/branding','seed-data','.next'])mkdirSync(join(temp,d),{recursive:true});
 const stale=['src/lib/preview-data.ts','src/lib/preview-cart.ts','src/app/track/carrier-open.tsx','public/preview/old.svg'];
 const kept=['.env.local','seed-data/catalogue.csv','src/lib/reference-discovery.ts','public/branding/logo.jpg'];
 writeFileSync(join(temp,'package.json'),'{"name":"pratap-tools"}');for(const p of [...stale,...kept])writeFileSync(join(temp,p),'test');
 assert.equal(cleanObsolete(temp).length,4);for(const p of stale)assert.equal(existsSync(join(temp,p)),false);for(const p of kept)assert.equal(readFileSync(join(temp,p),'utf8'),'test');
 assert.equal(cleanObsolete(temp).length,0);
 }finally{rmSync(temp,{recursive:true,force:true});}
});
