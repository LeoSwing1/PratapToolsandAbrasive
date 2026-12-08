import test from 'node:test';import assert from 'node:assert/strict';import {readFileSync} from 'node:fs';const read=p=>readFileSync(p,'utf8');
test('account checks configuration before creating auth session',()=>assert.match(read('src/app/account/page.tsx'),/if\(!databaseConfigured\(\)\)return <Unavailable\/>;let user;try\{const auth=await session\(\)/));
test('admin fails closed on missing configuration',()=>assert.match(read('src/lib/db.ts'),/if\(!databaseConfigured\(\)\)return false/));
test('shader includes motion and cleanup safeguards',()=>{const s=read('src/app/aurora.tsx');for(const token of ['prefers-reduced-motion','IntersectionObserver','cancelAnimationFrame','deleteProgram','document.hidden'])assert.ok(s.includes(token));});
test('promotion no longer uses fixed global aside',()=>assert.ok(!read('src/app/shop.tsx').includes('<aside className="pt-promo">')));
