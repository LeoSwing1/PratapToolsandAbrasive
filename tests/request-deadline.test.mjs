import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {withDeadline, deadlineMs, DatabaseTimeout, DEFAULT_DEADLINE_MS} from '../src/lib/request-deadline.ts';

const read = p => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const never = () => new Promise(() => {});          // a request that never settles
const hang = (_input, init) => new Promise((_resolve, reject) => {
  init?.signal?.addEventListener('abort', () => reject(new Error('aborted')), {once: true});
});

test('a hanging request fails at the deadline instead of waiting forever', async () => {
  const fetchish = withDeadline(hang, 60);
  const started = Date.now();
  await assert.rejects(() => fetchish('https://example.invalid/x'), DatabaseTimeout);
  assert.ok(Date.now() - started < 2000, 'it must settle promptly, not hang');
});

test('a normal response passes straight through and clears its timer', async () => {
  const ok = async () => new Response('{"ok":true}', {status: 200});
  const res = await withDeadline(ok, 1000)('https://example.invalid/x');
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), {ok: true});
});

test('an error that is not a timeout is reported as itself', async () => {
  const boom = async () => {throw new TypeError('network down');};
  await assert.rejects(() => withDeadline(boom, 1000)('https://example.invalid/x'), TypeError);
});

test("a caller's own abort is respected and never mislabelled as a timeout", async () => {
  const controller = new AbortController();
  const pending = withDeadline(hang, 10_000)('https://example.invalid/x', {signal: controller.signal});
  controller.abort();
  await assert.rejects(pending, err => {
    assert.ok(!(err instanceof DatabaseTimeout), 'a caller abort is not a database timeout');
    return true;
  });
});

test('an already-aborted signal is handed to the inner fetch untouched', async () => {
  const controller = new AbortController();
  controller.abort();
  let seen = null;
  const spy = async (_i, init) => {seen = init?.signal; return new Response(null, {status: 204});};
  await withDeadline(spy, 1000)('https://example.invalid/x', {signal: controller.signal});
  assert.equal(seen, controller.signal);
});

test('the deadline is configurable but a nonsense value cannot disable it', () => {
  assert.equal(deadlineMs({}), DEFAULT_DEADLINE_MS);
  assert.equal(deadlineMs({SUPABASE_TIMEOUT_MS: '2500'}), 2500);
  for (const bad of ['0', '-1', 'abc', '99999999', '10', '', '   '])
    assert.equal(deadlineMs({SUPABASE_TIMEOUT_MS: bad}), DEFAULT_DEADLINE_MS, bad);
});

test('every Supabase client is bounded, so an outage cannot hang a page forever', () => {
  const db = read('src/lib/db.ts');
  assert.match(db, /withDeadline\(fetch,deadlineMs\(\)\)/);
  // Both the service-role client and the cookie-bound session client.
  assert.equal((db.match(/withDeadline\(fetch,deadlineMs\(\)\)/g) || []).length, 2);
});

test('pending pages keep the small logo non-blocking and off the home route', () => {
  const loader = read('src/app/brand-loader.tsx');
  const fallback = read('src/app/loading.tsx');
  assert.match(loader, /width="36" height="36"/);
  assert.doesNotMatch(loader, /sessionStorage|LOADING STORE|overlay|100dvh/i);
  assert.match(fallback, /usePathname\(\)==='\/'/);
  assert.match(fallback, /!home&&<BrandLoader\/>/);
  assert.match(read('src/app/route-skeletons.tsx'), /<BrandLoader label=\{title\}/);
  assert.match(read('src/app/mobile-33.css'), /\.pt-brandload\{[^}]*pointer-events:none/);
});

test('stalled JSON after headers times out and cancels the upstream reader',async()=>{
 let cancelled=false;
 const get=withDeadline(async()=>new Response(new ReadableStream({
  start(c){c.enqueue(new TextEncoder().encode('{"ok":'));},cancel(){cancelled=true}
 }),{headers:{'x-test':'ok'},status:206}),60);
 const res=await get('https://example.invalid');
 assert.equal(res.status,206);
 assert.equal(res.headers.get('x-test'),'ok');
 await assert.rejects(()=>res.json(),DatabaseTimeout);
 assert.equal(cancelled,true);
});
test('caller abort after headers preserves its own reason',async()=>{
 const a=new AbortController();
 const res=await withDeadline(async()=>new Response(new ReadableStream()),1000)('https://example.invalid',{signal:a.signal});
 a.abort(new Error('cancelled by caller'));
 await assert.rejects(()=>res.text(),/cancelled by caller/);
});
test('a non-cooperating fetch still respects the deadline',async()=>{
 await assert.rejects(()=>withDeadline(never,50)('https://example.invalid'),DatabaseTimeout);
});
