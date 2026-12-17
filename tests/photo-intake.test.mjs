import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {matchReferenceImages,missingPhotographs} from '../src/lib/reference-image-match.ts';

const model=(id,sku,brand,m,image=null)=>({id,proposed_sku:sku,brand,model:m,image_path:image});
const file=(name,size=50000,type='image/jpeg')=>({name,size,type});
const MODELS=[
 model('1','PT-BOSCH-BH426','Bosch','BH 426'),
 model('2','PT-BOSCH-GBH220','Bosch','GBH 220'),
 model('3','PT-MAKITA-HP1630','Makita','HP1630'),
 model('4','PT-EASTMAN-EID650','Eastman','EID 650','/photos/eid650.jpg')
];

test('exact SKU filenames match one model',()=>{
 const [row]=matchReferenceImages([file('PT-BOSCH-BH426.jpg')],MODELS);
 assert.equal(row.model?.id,'1');
 assert.equal(row.error,null);
});

test('a model number alone never attaches a photograph; it only suggests a rename',()=>{
 const [row]=matchReferenceImages([file('BH 426.png',40000,'image/png')],MODELS);
 assert.equal(row.model,null,'a bare model number must not select a model');
 assert.match(row.error,/No exact SKU match/);
 assert.match(row.suggestion,/Rename to PT-BOSCH-BH426/);
});

test('a punctuation-only difference is suggested, not silently accepted',()=>{
 const [row]=matchReferenceImages([file('pt_bosch_bh426.JPEG')],MODELS);
 assert.equal(row.model,null);
 assert.match(row.suggestion,/Rename to PT-BOSCH-BH426/);
});

test('nothing is guessed: unmatched, ambiguous and oversized files are reported, not attached',()=>{
 const rows=matchReferenceImages([
  file('angle-grinder-photo.jpg'),
  file('PT-BOSCH-BH426.jpg'),file('PT-BOSCH-BH426.webp',40000,'image/webp'), // two files, one model
  file('PT-MAKITA-HP1630.jpg',9*1024*1024),           // too large
  file('PT-MAKITA-HP1630.txt',40000,'text/plain'),    // not an image
  file('PT-EASTMAN-EID650.jpg')                       // already has an approved image
 ],MODELS);
 assert.equal(rows[0].model,null);
 assert.match(rows[0].error,/No exact SKU match/);
 assert.match(rows[1].error,/Several files match this model/);
 assert.match(rows[2].error,/Several files match this model/);
 assert.match(rows[3].error,/Unsupported image or size/);
 assert.match(rows[4].error,/Unsupported image or size/);
 assert.match(rows[5].error,/Existing approved image/);
 assert.equal(rows.filter(r=>!r.error).length,0);
});

test('the missing-photograph queue is counted from the catalogue',()=>{
 const q=missingPhotographs(MODELS);
 assert.equal(q.total,4);
 assert.equal(q.withImage,1);
 assert.equal(q.missing.length,3);
 assert.deepEqual(q.byBrand,[['Bosch',2],['Makita',1]]);
});

test('the uploader keeps its safeguards and adds folder intake and previews',()=>{
 const ui=readFileSync('src/app/admin/reference-catalogue/bulk-images.tsx','utf8');
 // existing guarantees preserved
 assert.match(ui,/only_missing','yes'/);
 assert.match(ui,/useFormGuidance/);
 assert.match(ui,/\/api\/admin\/reference-photo/);
 assert.match(ui,/form\.set\('confirm','yes'\)/);
 // new behaviour
 assert.match(ui,/webkitGetAsEntry/);
 assert.match(ui,/admin-photo-hint/);
 assert.match(ui,/createObjectURL/);
 assert.match(ui,/revokeObjectURL/);      // previews are released again
 assert.match(ui,/perFileSource/);
 assert.match(ui,/Missing photograph queue/);
 // a blocked row is never uploaded
 assert.match(ui,/if\(row\.error\|\|!row\.model\|\|results\[i\]==='Saved'\)continue;/);
});
