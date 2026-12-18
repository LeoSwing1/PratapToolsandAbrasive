import test from 'node:test';
import assert from 'node:assert/strict';
import {previewCatalogue,columns} from '../src/lib/catalogue-import.ts';

const H=columns.join(',');
const row=(csv)=>previewCatalogue(H+'\n'+csv).errors[0]??'';
const VALID='PT-X,Drill,,Drilling,8467,18,3200.00,5';

test('a valid row still imports, so the clearer messages did not loosen a rule', () => {
 const p=previewCatalogue(H+'\n'+VALID);
 assert.deepEqual(p.errors,[]);
 assert.deepEqual(p.rows,[{sku:'PT-X',name:'Drill',description:'',category:'Drilling',
  hsn:'8467',gst_bps:1800,price_paise:320000,stock:5}]);
});

test('the Commissioning sheet is recognised and the owner is sent to the right screen', () => {
 const commissioning='SKU,Product name,Brand,Model,Category,Subcategory,HSN,GST %,MRP (INR),Selling price (INR),Stock on hand,Status';
 assert.throws(()=>previewCatalogue(commissioning+'\nA,B,C,D,E,F,G,H,I,J,K,L'),
  /Commissioning sheet.*Products → Commissioning/s);
});

test('a header mismatch shows what was expected against what arrived', () => {
 assert.throws(()=>previewCatalogue('sku,name,price\nA,B,1'),/Expected: sku,name,description/);
 assert.throws(()=>previewCatalogue('sku,name,price\nA,B,1'),/Received: sku,name,price/);
});

test('each missing mandatory field is named rather than lumped together', () => {
 assert.match(row('PT-X,Drill,,Drilling,,18,3200.00,5'),/HSN is required/);
 assert.match(row('PT-X,Drill,,Drilling,8467,18,,5'),/Selling price is required/);
 assert.match(row('PT-X,Drill,,Drilling,8467,18,3200.00,'),/Stock is required/);
 assert.match(row('PT-X,Drill,,Drilling,8467,,3200.00,5'),/GST % is required/);
 assert.match(row(',Drill,,Drilling,8467,18,3200.00,5'),/SKU is required/);
 assert.match(row('PT-X,,,Drilling,8467,18,3200.00,5'),/Product name is required/);
 assert.match(row('PT-X,Drill,,,8467,18,3200.00,5'),/Category is required/);
});

test('a malformed value is quoted back so the owner can see what they typed', () => {
 assert.match(row('PT-X,Drill,,Drilling,84,18,3200.00,5'),/4 to 8 digits.*not "84"/);
 assert.match(row('PT-X,Drill,,Drilling,8467,18,"3,200.00",5'),/no comma, no currency symbol/);
 assert.match(row('PT-X,Drill,,Drilling,8467,18,3200.00,abc'),/whole number from 0 to 100000, not "abc"/);
});

test('the rules themselves are unchanged', () => {
 assert.match(row('PT-X,Drill,,Drilling,8467,18,0.00,5'),/above zero/);
 assert.match(row('PT-X,Drill,,Drilling,8467,18,3200.00,100001'),/0 to 100000/);
 assert.match(row('PT-X,Drill,,Drilling,123456789,18,3200.00,5'),/4 to 8 digits/);
 assert.equal(previewCatalogue(H+'\n'+VALID+'\n'+VALID).errors.filter(e=>/Duplicate SKU/.test(e)).length,1);
 assert.match(previewCatalogue(H+'\n'+VALID,['PT-X']).errors[0],/Existing SKU/);
 assert.match(row('PT-X,Drill,,Drilling,8467,18,3200.00'),/expected 8, found 7/);
});

test('stock of zero is accepted, because no stock yet is a real answer', () => {
 assert.deepEqual(previewCatalogue(H+'\nPT-X,Drill,,Drilling,8467,18,3200.00,0').errors,[]);
});
