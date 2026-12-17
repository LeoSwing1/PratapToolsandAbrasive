import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {launchChecks, launchSummary} from '../src/lib/launch-core.ts';

const read = p => readFileSync(new URL('../' + p, import.meta.url), 'utf8');

const blank = {
  administrators: 0, published_products: 0, sellable_products: 0, products_missing_hsn: 0,
  active_zones: 0, cod_zones: 0, unmapped_zones: 0, checkout_enabled: false, prepaid_enabled: false,
  destination_guard: false, billing_approved: false, automation_enabled: false, auto_invoice: false,
  auto_shipment: false, package_profiles: 0, last_worker_finished: null, last_worker_status: null,
  jobs_review: 0, owner_alerts_review: 0, print_jobs_waiting: 0, media_bucket: false,
};

test('every check names what is required and, when unmet, why it stops the owner', () => {
  for (const c of launchChecks(blank, {})) {
    assert.ok(c.requirement.length > 10, `${c.name} has no requirement`);
    assert.ok(c.action.length > 3, `${c.name} has no action label`);
    assert.match(c.href, /^\/admin\//, `${c.name} must link into the workspace`);
    assert.ok(['blocking', 'recommended'].includes(c.severity), c.name);
    if (!c.ok) assert.ok(c.blocker && c.blocker.length > 10, `${c.name} gives no reason`);
    else assert.equal(c.blocker, null, `${c.name} is satisfied but still reports a blocker`);
  }
});

test('an empty workspace cannot launch, and says so by blocking reasons only', () => {
  const s = launchSummary(launchChecks(blank, {}));
  assert.equal(s.canLaunch, false);
  assert.ok(s.blocking.includes('Business identity'));
  assert.ok(s.blocking.includes('Administrator'));
  assert.ok(s.blocking.includes('Sellable catalogue'));
  assert.ok(s.ready < s.total);
  assert.ok(s.percent >= 0 && s.percent <= 100);
});

test('recommended gaps never block launch', () => {
  const checks = launchChecks(blank, {});
  const photos = checks.find(c => c.name === 'Product photographs');
  assert.equal(photos.severity, 'recommended');
  const only = launchSummary(checks.filter(c => c.severity === 'recommended'));
  assert.equal(only.canLaunch, true, 'recommended-only gaps must not block launch');
});

test('business identity reports exactly which seller fields are missing', () => {
  const partial = launchChecks(blank, {}, Date.now(),
    {seller_name: 'NEW PRATAP TOOL & ABRASIVE', seller_gstin: null, seller_address: 'Ghaziabad', seller_state_code: '09'});
  const id = partial.find(c => c.name === 'Business identity');
  assert.equal(id.ok, false);
  assert.match(id.detail, /GSTIN/);
  assert.match(id.blocker, /GST invoice cannot be issued/);

  const complete = launchChecks(blank, {}, Date.now(),
    {seller_name: 'NEW PRATAP TOOL & ABRASIVE', seller_gstin: '09AAVFV8024A1ZW', seller_address: 'Ghaziabad', seller_state_code: '09'});
  assert.equal(complete.find(c => c.name === 'Business identity').ok, true);
});

test('Cashfree sandbox is never reported as production authorization', () => {
  const sandbox = launchChecks(blank, {
    CASHFREE_CHECKOUT_ENABLED: 'true',
    CASHFREE_SANDBOX_CLIENT_ID: 'sandbox-id', CASHFREE_SANDBOX_CLIENT_SECRET: 'sandbox-secret',
  }).find(c => c.name === 'Cashfree authorization');
  assert.equal(sandbox.ok, false);
  assert.match(sandbox.detail, /Sandbox only/);
  assert.match(sandbox.blocker, /PNB bank verification/);

  const off = launchChecks(blank, {}).find(c => c.name === 'Cashfree authorization');
  assert.equal(off.ok, false);
  assert.match(off.detail, /disabled/);
});

test('the migration row compares the database against the manifest, not a written-in number', async () => {
  const {MIGRATION_COUNT} = await import('../src/lib/migration-manifest.ts');
  const row = v => launchChecks(blank, {}, Date.now(), {schema_version: v}).find(c => c.name === 'Database migrations');

  const behind = row(MIGRATION_COUNT - 1);
  assert.equal(behind.ok, false);
  assert.match(behind.blocker, /db:migrate/);
  assert.match(behind.detail, new RegExp(`${MIGRATION_COUNT - 1} of ${MIGRATION_COUNT}`));

  assert.equal(row(MIGRATION_COUNT).ok, true, 'a fully migrated database must not read as behind');
});

test('rows needing migration 059 report unavailable instead of claiming readiness', () => {
  const checks = launchChecks(blank, {});
  for (const name of ['Pricing', 'Product photographs', 'Product specifications', 'Employee access']) {
    const c = checks.find(x => x.name === name);
    assert.equal(c.ok, false, `${name} must not read as ready without its data`);
    assert.match(c.detail, /not available until migration 059/i, name);
  }
});

test('migration 059 is additive and leaves the existing readiness function alone', () => {
  const sql = read('supabase/migrations/059_launch_readiness_detail.sql');
  assert.match(sql, /create function public\.launch_readiness_detail/);
  assert.doesNotMatch(sql, /drop (function|table)/i);
  assert.doesNotMatch(sql, /create or replace function public\.launch_readiness\(\)/);
  assert.match(sql, /revoke all on function public\.launch_readiness_detail\(\) from public, anon, authenticated/);
  assert.match(sql, /grant execute on function public\.launch_readiness_detail\(\) to service_role/);
  assert.match(sql, /^begin;/);
  assert.match(sql, /commit;\s*$/);
});

test('the board asks the three owner questions and offers a Fix now route', () => {
  const board = read('src/app/admin/launch/launch-board.tsx');
  assert.match(board, /What is missing/);
  assert.match(board, /Why this stops you/);
  assert.match(board, /What is required/);
  assert.match(board, /Fix now/);
  assert.match(board, /role="dialog"/);
  assert.match(board, /aria-modal="true"/);
  // The page must tolerate a database without migration 059.
  const page = read('src/app/admin/launch/page.tsx');
  assert.match(page, /launch_readiness_detail/);
  assert.match(page, /catch\{/);
});
