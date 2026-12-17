# Master 32 — Cashfree customer checkout and order timeline

Cumulative continuation of Master 31. Extract at the existing project root (no nested folder).
`.env.local`, the Supabase CA certificate, provider credentials, database and all 58 migrations
are untouched. **No new migration is required.** No dependency changed; no lockfile is shipped.

## Windows CMD

```cmd
cd /d C:\CURRENT-PROJECTS\pratap-ecom
rem stop the running dev server first (Ctrl+C in its window)
npm run clean:obsolete
npm run typecheck
npm test
npm run build
npm run dev
```

## 1. Cashfree customer checkout — built, fixture-tested, sandbox only

Cashfree is the selected provider and nothing falls back to Razorpay. New files:

| File | Role |
|---|---|
| `src/lib/cashfree-checkout-core.ts` | Pure rules: environment gating, order reference derivation, idempotency keys, amount conversion, return/notify URLs, customer details, response validation, payment view, webhook parsing |
| `src/lib/cashfree-checkout.ts` | Adapter with an **injectable `fetch`**: create order, resume session, read evidence, read raw state, refund, settlements |
| `src/app/api/payments/cashfree/return/route.ts` | Return URL: verifies with the provider, captures, redirects to the outcome screen |
| `src/app/api/payments/cashfree/webhook/route.ts` | Signed webhook: raw-byte signature, re-read evidence, capture |
| `src/app/order/[id]/payment/page.tsx` | Paid / pending / failed outcome screens, with a one-shot celebration on success |

Changed: `/api/checkout` branches by provider and stores the Cashfree order reference in the
existing `gateway_order_id` column; the checkout client loads the Cashfree v3 SDK instead of
Razorpay when the server says so; `prepaidAvailable()` recognises a configured Cashfree checkout.

### How production stays off

`checkoutMode()` returns `disabled` unless `CASHFREE_CHECKOUT_ENABLED=true`. It returns
`production` **only** when live credentials exist **and** `CASHFREE_PRODUCTION_APPROVED=true` —
two separate switches, so neither can be flipped by accident. A deployment with
`NODE_ENV=production` or `VERCEL_ENV=production` and no approval returns `disabled` rather than
quietly using sandbox money.

To develop against the sandbox, add to `.env.local`:

```
CASHFREE_CHECKOUT_ENABLED=true
CASHFREE_SANDBOX_CLIENT_ID=TEST...
CASHFREE_SANDBOX_CLIENT_SECRET=cfsk_ma_test_...
APP_ORIGIN=http://localhost:3000
```

Register the webhook at `<APP_ORIGIN>/api/payments/cashfree/webhook` in the Cashfree dashboard.
Leave `CASHFREE_PRODUCTION_APPROVED` unset until PNB verification and merchant approval are done.

### What cannot be faked

* An order is marked paid only through the existing `capture_order` RPC, keyed on the provider
  event id, so a replayed webhook cannot capture twice.
* The webhook body is treated as a notification, not proof: order and payment evidence are
  re-read from Cashfree and validated before any capture.
* Landing on the return URL proves nothing — it reads the real outcome first, and the outcome
  screen renders stored order state, never the query string.
* The signature is checked over the exact raw bytes before the body is parsed.
* A mismatched amount, currency, order reference or ambiguous payment set is refused, not stored.

## 2. Order timeline

`src/lib/order-timeline.ts` (pure) turns the order, invoice, shipment and stored courier scans
into: Confirmed → Processing → Packed → Dispatched → In transit → Out for delivery → Delivered,
rendered on `/track/[id]`.

A step is `done` only when a database record says so, and it carries that record's own timestamp.
Everything past the furthest real event is `pending`, labelled "Not yet reported by the courier",
with no time against it. Unrecognised courier scans never invent a stage. RTO, undelivered, lost,
damaged and cancellation scans are surfaced as a problem row and never shown as progress.

## Verification

| Check | Result |
|---|---|
| TypeScript `tsc --noEmit` | Passed |
| Node regression suite | **382 / 382** (354 inherited + 28 new) |
| Production build | Passed — 42/42 pages |

New suites: `tests/cashfree-checkout.test.mjs` (20), `tests/order-timeline.test.mjs` (8).

The Cashfree tests drive the adapter through an injected `fetch` and assert the request URL,
method, headers, API version, idempotency key and body against the documented API, then assert
that mismatched, ambiguous or error responses are rejected. **These are fixtures. No live
Cashfree connection has been made from this environment** — `CASHFREE_SANDBOX_CLIENT_ID` and
`_SECRET` are empty in `.env.local`, so the first real sandbox call will happen on your machine.

## Acceptance checks

1. With sandbox credentials set, place a prepaid order — the Cashfree hosted page opens, and
   returning lands on `/order/<id>/payment` showing the real outcome.
2. Replay the same webhook twice — the second is acknowledged and captures nothing.
3. Open `/track/<id>` for an order with courier scans — the timeline shows real timestamps and
   marks the rest as not yet reported.
4. Unset `CASHFREE_CHECKOUT_ENABLED` — prepaid disappears from checkout and COD still works.

## Still open

* **Sandbox credentials.** Everything above is unexercised against the real sandbox until
  `CASHFREE_SANDBOX_CLIENT_ID` / `_SECRET` are filled in.
* **Shiprocket** — the chain is implemented and has no credentials to log in with.
* **127 of 169 photographs** — the intake workspace, exact-SKU matching and missing queue are
  ready; the photographs themselves need the manufacturer's or distributor's permission.
* **Purchase-to-publication**, packer/mover operations, automated billing, Brevo sends and
  settlement reconciliation are implemented but unexercised without a database and credentials.
