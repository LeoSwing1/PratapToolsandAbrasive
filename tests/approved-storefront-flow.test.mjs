import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {normaliseMobile,normaliseReference} from '../src/lib/order-lookup-core.ts';

const read=p=>readFileSync(p,'utf8');

test('approved storefront offers no customer sign in and keeps guest tracking',()=>{
 const shop=read('src/app/shop.tsx');
 assert.match(shop,/href="\/track" aria-label="Track orders"/);
 assert.doesNotMatch(shop,/Sign In/);
 // the wishlist entry only appears for an existing authenticated account
 assert.match(shop,/\{authenticated&&<Link className="ap-action ap-action-icononly" href="\/account\/preferences"/);
});

test('add to cart raises the thank you confirmation with an open cart action',()=>{
 const shop=read('src/app/shop.tsx');
 assert.match(shop,/setConfirm\(\{id,quantity:Math\.abs\(delta\)\}\)/);
 assert.match(shop,/Thank you for shopping!/);
 assert.match(shop,/Open Cart/);
 // buy now still bypasses the dialog and goes straight to checkout
 assert.match(shop,/if\(buyNow\)\{window\.location\.assign\('\/checkout'\);return\}/);
});

test('guest tracking input is normalised before any lookup',()=>{
 assert.equal(normaliseMobile('+91 98718 45632'),'9871845632');
 assert.equal(normaliseMobile('098718-45632'),'9871845632');
 assert.equal(normaliseMobile('12345'),'');
 assert.equal(normaliseMobile('1234567890'),'');
 assert.equal(normaliseReference(' #7f3a91c2 '),'7F3A91C2');
});

test('guest tracking lookup needs both the reference and the recorded mobile',()=>{
 const sql=read('supabase/migrations/057_guest_order_tracking.sql');
 assert.match(sql,/customer_mobile !~ '\^\[6-9\]\[0-9\]\{9\}\$'/);
 assert.match(sql,/returns uuid/);
 assert.match(sql,/revoke execute on function public.find_order_by_reference\(text,text\) from public,anon,authenticated/);
 // nothing but the order id may leave the function
 assert.doesNotMatch(sql,/select o\.customer_name|o\.email|o\.address|o\.total_paise/);
});

test('new brand is created and selected inside the add product flow before the product is saved',()=>{
 const page=read('src/app/admin/catalogue/page.tsx');
 assert.match(page,/async function createBrand\(f:FormData\)/);
 assert.match(page,/if\(!await admin\(\)\)throw Error\('Unauthorized'\)/);
 assert.match(page,/from\('shop_brands'\)\.insert/);
 assert.match(page,/\/admin\/catalogue\?brand='\+r\.data\.id/);
 assert.match(page,/defaultValue=\{selectedBrand\}/);
 // the draft still starts at zero stock and routes to the lot receipt
 assert.match(page,/stock:0,active:false/);
 assert.match(page,/receiving\?pid=/);
});

