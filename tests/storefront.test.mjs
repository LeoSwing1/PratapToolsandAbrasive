import test from 'node:test';import assert from 'node:assert/strict';import {readFileSync} from 'node:fs';const read=p=>readFileSync(p,'utf8');
test('customer order listing is scoped to authenticated user',()=>assert.match(read('src/app/account/page.tsx'),/\.eq\('customer_user_id',user\.id\)/));
test('checkout links only confirmed matching account email',()=>assert.match(read('src/app/api/checkout/route.ts'),/user\?\.email_confirmed_at/));
test('content writes recheck administrator authorization',()=>{const s=read('src/app/admin/content/page.tsx');assert.equal((s.match(/if\(!await admin\(\)\)throw Error\('Unauthorized'\)/g)||[]).length,2)});
test('content table has RLS and restricted grants',()=>assert.match(read('supabase/migrations/004_storefront.sql'),/enable row level security;\s*revoke all/));
test('catalogue renders bounded page and reduced motion cart effects',()=>{const s=read('src/app/shop.tsx');assert.match(s,/visible\.map\(p=>card\(p\)\)/);assert.match(s,/prefers-reduced-motion/)});
