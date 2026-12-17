import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const read = p => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/060_payment_environment_isolation.sql');

/* These assertions pin the shape of the guarantee. The guarantee itself was exercised against a
   real PostgreSQL 16 database during Master 33 verification: a sandbox order was refused an
   invoice, a finance entry and a print job; a production order was accepted; and an attempt to
   relabel a sandbox order as production was refused. See docs/master33/VERIFICATION.md. */

test('an order records which provider and which environment produced its payment', () => {
  assert.match(sql, /add column payment_provider text/);
  assert.match(sql, /payment_provider in \('cod','cashfree','razorpay'\)/);
  assert.match(sql, /add column payment_environment text not null default 'none'/);
  assert.match(sql, /payment_environment in \('none','sandbox','production'\)/);
  assert.match(sql, /add column payment_evidence jsonb/);
});

test('sandbox orders are barred from every commercial record, in the database', () => {
  assert.match(sql, /create function public\.guard_sandbox_isolation\(\)/);
  for (const table of ['invoices', 'shipments', 'finance_entries', 'print_jobs'])
    assert.match(sql, new RegExp(`create trigger ${table}_no_sandbox\\s+before insert on public\\.${table}`),
      `${table} must be guarded`);
  assert.match(sql, /raise exception 'Sandbox order % cannot generate commercial % records'/);
});

test('an environment cannot be relabelled once set, which would walk an order past the guards', () => {
  assert.match(sql, /create function public\.guard_environment_immutable\(\)/);
  assert.match(sql, /create trigger orders_environment_immutable before update on public\.orders/);
  assert.match(sql, /old\.payment_environment <> 'none'/);
});

test('the migration is additive and reclassifies no historical payment', () => {
  assert.match(sql, /^begin;/);
  assert.match(sql, /commit;\s*$/);
  assert.doesNotMatch(sql, /drop (table|column|function)/i);
  // No backfill may infer an environment from an existing gateway reference.
  assert.doesNotMatch(sql, /update public\.orders set payment_environment/i);
});

test('checkout stores the provider and environment with the gateway reference', () => {
  const route = read('src/app/api/checkout/route.ts');
  assert.match(route, /payment_provider:provider/);
  assert.match(route, /payment_environment:environment/);
  // Master 34: a customer payment can only be production, and the route asserts it.
  assert.match(route, /if\(client\.mode!=='production'\)throw Error/);
  assert.match(route, /environment='production'/);
});

test('the sandbox lab still never writes commercial records itself', () => {
  const lab = read('src/lib/cashfree-lab.ts');
  assert.doesNotMatch(lab, /place_order|record_finance/);
});

/* ── Master 34: isolation moved ahead of order creation ──────────────────── */

test('a sandbox environment never offers prepaid checkout to a customer', async () => {
  const {customerCheckoutMode, checkoutMode} = await import('../src/lib/cashfree-checkout-core.ts');
  const {prepaidAvailable} = await import('../src/lib/cashfree-lab-core.ts');

  const sandbox = {
    CHECKOUT_PREPAID_PROVIDER: 'cashfree', CASHFREE_CHECKOUT_ENABLED: 'true',
    CASHFREE_SANDBOX_CLIENT_ID: 'TESTabc123', CASHFREE_SANDBOX_CLIENT_SECRET: 'sandbox-secret',
  };
  // The adapter may still reach sandbox for the owner lab...
  assert.equal(checkoutMode(sandbox), 'sandbox');
  // ...but a customer is never offered it, which is what gates order creation.
  assert.equal(customerCheckoutMode(sandbox), 'disabled');
  assert.equal(prepaidAvailable(sandbox), false);

  const production = {
    CHECKOUT_PREPAID_PROVIDER: 'cashfree', CASHFREE_CHECKOUT_ENABLED: 'true',
    CASHFREE_CLIENT_ID: 'live-id', CASHFREE_CLIENT_SECRET: 'live-secret',
    CASHFREE_PRODUCTION_APPROVED: 'true',
  };
  assert.equal(customerCheckoutMode(production), 'production');
  assert.equal(prepaidAvailable(production), true);

  // Live credentials without the explicit approval flag are still not customer-facing.
  assert.equal(customerCheckoutMode({...production, CASHFREE_PRODUCTION_APPROVED: 'false'}), 'disabled');
});

test('checkout refuses an unavailable prepaid method before it places the order', () => {
  const route = read('src/app/api/checkout/route.ts');
  const gate = route.indexOf("body.method==='prepaid'&&!prepaidAvailable()");
  const place = route.indexOf("rpc('place_order_v3'");
  assert.ok(gate > 0 && place > 0, 'both the gate and the placement must exist');
  assert.ok(gate < place, 'the sandbox gate must run before place_order_v3 allocates stock');
  assert.match(route, /No order has been created/);
  assert.match(route, /Customer checkout resolved a non-production Cashfree environment/);
});

test('the database refuses to create a sandbox order at all', () => {
  const sql = read('supabase/migrations/061_sandbox_pre_order_isolation.sql');
  assert.match(sql, /create function public\.guard_no_sandbox_order\(\)/);
  assert.match(sql, /create trigger orders_no_sandbox_insert before insert on public\.orders/);
  assert.match(sql, /A sandbox payment cannot create a commercial order/);
  // Defence in depth over the remaining commercial effects.
  assert.match(sql, /create trigger lot_movements_no_sandbox before insert on public\.inventory_lot_movements/);
  assert.match(sql, /create trigger owner_alerts_no_sandbox before insert on public\.owner_alerts/);
  assert.match(sql, /add column payment_verified_at timestamptz/);
  assert.doesNotMatch(sql, /drop (table|column|function)/i);
});
