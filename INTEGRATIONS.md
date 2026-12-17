# Integrations — what is wired, what is configured, what is left

Last audited: **16 December 2026**, against the `.env.local` in this archive.

There are two separate questions for every integration, and this document keeps them apart:

* **Code** — is the adapter written, tested and reachable from the UI?
* **Configured / live** — are real credentials present, is the feature switch on, and has it been
  verified against the real provider?

Almost everything is **code complete**. Most providers are **not configured yet** — the credential
slots in `.env.local` are empty. Nothing in this project invents a provider response, so a feature
with empty credentials simply stays off rather than pretending to work.

Legend: ✅ done · ⚙️ code ready, needs credentials/switch · ⛔ not started · 🔒 needs an owner decision

---

## 1. Summary table

| # | Integration | Purpose | Code | Configured in `.env.local` | Verified live |
|---|---|---|---|---|---|
| 1 | **Supabase database** | All business data, RLS, 57 migrations | ✅ | ✅ URL + publishable + secret + `DATABASE_URL` + CA cert | ⚙️ migrations 056–057 not applied yet |
| 2 | **Supabase auth** | Owner, staff and customer accounts | ✅ | ✅ | ⚙️ `PT_ADMIN_EMAIL` empty — owner account not created |
| 3 | **Brevo email** | Order, invoice, owner and auth email | ✅ | ✅ API key + sender + from-address, `NOTIFICATIONS_ENABLED=true` | ⚙️ inbox delivery not tested from here |
| 4 | **Shiprocket** | Serviceability, shipment, AWB, label, pickup, tracking | ✅ | ⛔ email/password/pickup location/pincode all **empty**, `SHIPROCKET_ENABLED=false` | ⛔ |
| 5 | **Cashfree** | Prepaid checkout (selected provider) | ⚙️ sandbox only | ⛔ `CHECKOUT_PREPAID_PROVIDER=cashfree` but client id/secret **empty** | ⛔ |
| 6 | **Razorpay** | Alternative prepaid checkout + webhook | ✅ | ⛔ key id/secret/webhook secret **empty** | ⛔ |
| 7 | **WhatsApp Cloud API** | Order updates to owner and customer | ✅ | ⛔ phone id/token/templates **empty**, `WHATSAPP_ENABLED=false` | ⛔ |
| 8 | **Print agent** | Local label / A4 printing | ✅ | ⛔ `PRINT_AGENT_ENABLED=false`, token **empty** | ⛔ |
| 9 | **Invoicing (GST)** | Tax invoice numbering + PDF | ✅ | ✅ runs on the database, no external provider | ⚙️ needs owner GST/billing approval |
| 10 | **Scheduler / worker** | Queues, retries, tracking polls, reports | ✅ | ✅ `CRON_SECRET` set, 30 s interval | ⚙️ worker not running here |
| 11 | **Guest order tracking** *(new)* | Order no. + mobile → live Shiprocket scan | ✅ | ⛔ `PT_TRACK_SECRET` not set, migration 057 not applied | ⛔ |
| 12 | **Live purchase ticker** *(new)* | Red "LIVE NOW" strip on the home page | ✅ | 🔒 off by default, migration 056 not applied | 🔒 consent decision |
| 13 | **Storefront CMS** | Banners, campaigns, coupons, content | ✅ | ✅ database-driven | ⚙️ owner must create the first banner |
| 14 | **Catalogue + FIFO stock** | Products, brands, HSN, lots, costs | ✅ | ✅ | ⚙️ owner enters real stock and prices |
| 15 | **Staff stations** | Packer / Dispatch / Stock panel | ✅ | ✅ | ⚙️ staff accounts not created |
| 16 | **Bank / settlement import** | COD remittance and bank matching | ✅ | ⛔ `FINANCE_SYNC_ENABLED=false` | ⛔ |
| 17 | **Returns / reverse pickup** | Return requests, credit notes | ✅ | ⛔ `REVERSE_SHIPPING_ENABLED=false`, `REFUNDS_ENABLED=false` | ⛔ |

---

## 2. Each integration in detail

### 1. Supabase database — ✅ code, ✅ configured
Every order, product, cart, invoice, lot and audit row lives here. 57 migrations in
`supabase/migrations/`, applied with `npm run db:migrate`.

**Left to do:** apply the two new migrations, `056_live_activity_identity.sql` and
`057_guest_order_tracking.sql`. Nothing else in the schema changed.

### 2. Supabase auth — ✅ code, ⚙️ owner account missing
Owner signs in at `/admin/login`, staff at `/staff`, customers (optional, not promoted on the
storefront) at `/account/login`.

**Left to do:** set `PT_ADMIN_EMAIL` and run `npm run admin:grant` to create the owner account.

### 3. Brevo email — ✅ code, ✅ configured
`src/lib/mail-provider.ts` + `src/lib/notifications.ts`. Covers order confirmation, invoice
attachments to the owner (`OWNER_INVOICE_ATTACHMENTS=true`), customer invoice email
(`CUSTOMER_INVOICE_EMAILS=true`), the owner daily report (`OWNER_DAILY_REPORT_ENABLED=true`) and
Supabase auth templates.

**Left to do:** send one real test with `npm run email:test`, and confirm the sending domain is
authenticated (SPF/DKIM) so mail does not land in spam.

### 4. Shiprocket — ✅ code, ⛔ not configured
`src/lib/shiprocket.ts` + `src/lib/operations.ts`. The complete chain is implemented: serviceability
→ create shipment → assign AWB → generate label → schedule pickup → poll tracking → save scans to
Supabase → surface on `/admin/tracking` and on the customer's `/track/<id>`. COD remittance import
is in `src/lib/shiprocket-remittance.ts`.

**Left to do:** put real `SHIPROCKET_EMAIL`, `SHIPROCKET_PASSWORD`, `SHIPROCKET_PICKUP_LOCATION`
and `SHIPROCKET_PICKUP_PINCODE` in `.env.local`, then set `SHIPROCKET_ENABLED=true`. Test with one
real low-value order before enabling `AUTO_PICKUP_ENABLED` and
`CHECKOUT_REQUIRE_LIVE_SERVICEABILITY`.

### 5. Cashfree — ⚙️ sandbox code only, ⛔ not configured
`CHECKOUT_PREPAID_PROVIDER` is already set to `cashfree`, but only the **sandbox** commands exist
(`src/lib/cashfree-sandbox.ts`, `/admin/cashfree-sandbox`, `npm run cashfree:sandbox`): create
order, resume, inspect, full refund, settlement. There is **no production Cashfree checkout
session, redirect or webhook handler yet** — this is the largest remaining piece of work.

**Left to do:** merchant KYC and production credentials; then build the production create-order +
return-URL + webhook signature verification path, mirroring the existing Razorpay webhook. Until
then, prepaid checkout cannot go live on Cashfree. COD is unaffected.

### 6. Razorpay — ✅ code, ⛔ not configured
`src/lib/razorpay.ts`, `/api/payments/webhook`, `/api/payments/verify`, plus the reconciliation
path in `operations.ts` that only captures a single verified payment matching the order amount.
This is the one prepaid provider that is production-complete in code.

**Left to do:** decide Razorpay **or** Cashfree. If Razorpay: add the three keys, register the
webhook at `<APP_ORIGIN>/api/payments/webhook`, set `CHECKOUT_PREPAID_PROVIDER=razorpay`.

### 7. WhatsApp Cloud API — ✅ code, ⛔ not configured
`src/lib/whatsapp-core.ts` + `src/lib/communication-worker.ts`. Owner alerts and customer order
updates, both template-based and consent-gated (`OWNER_WHATSAPP_CONSENT`).

**Left to do:** Meta business number, permanent access token, approved message templates, then the
`WHATSAPP_*` keys and `WHATSAPP_ENABLED=true`.

### 8. Print agent — ✅ code, ⛔ not configured
`/api/print-agent` + `/admin/print-centre` + printer profiles and calibration. Routes labels to a
label printer and documents to A4, with per-submission evidence and hourly health reports.

**Left to do:** install the local print agent on the shop PC, set `PRINT_AGENT_TOKEN`, enable
`PRINT_AGENT_ENABLED`, calibrate one label and one A4 page.

### 9. GST invoicing — ✅ code
Invoice numbering, tax snapshot and PDF rendering run inside the database and `src/lib/invoice-pdf.ts`.
Business (B2B) GST invoices with GSTIN capture are in `src/lib/gst-checkout.ts`.

**Left to do:** owner approves seller billing details and the GST/fee policy in `/admin/settings`;
have your tax professional confirm the invoice format before the first live sale.

### 10. Scheduler / worker — ✅ code, ✅ configured
`npm run worker` (`scripts/run-scheduler.mjs`) drives queues, retries, tracking polls, cart
reminders and the owner daily report. `CRON_SECRET` is set; interval 30 s.

**Left to do:** run it alongside the app (`npm run local:start` starts both) and keep it running on
the server.

### 11. Guest order tracking — ✅ code (new this phase), ⛔ not configured
`/track` accepts an **order number or AWB plus the mobile number on the order**. On a match the
server calls Shiprocket, saves the scan, opens the filled-in tracking page and then the courier
portal. Rate-limited customer refresh, one per minute per shipment.

Files: `src/lib/order-lookup.ts`, `src/lib/order-lookup-core.ts`, `src/lib/track-token.ts`,
`src/app/track/*`, migration `057_guest_order_tracking.sql`.

**Left to do:** apply migration 057, set `PT_TRACK_SECRET` (any long random string). Live scans
additionally need Shiprocket (#4); without it the page still shows the stored order status.

### 12. Live purchase ticker — ✅ code (new this phase), 🔒 owner decision
Two sources behind one strip:
* **Default (unchanged):** aggregate only — 3+ delivered orders, 2-hour delay, no identity.
* **Opt-in (new):** first name + surname initial + city + relative time, from confirmed paid orders
  older than 10 minutes. No email, phone, address, order id or amount leaves the database function.

**Left to do:** apply migration 056. Then, **only if you are comfortable naming partially-masked
real buyers and their city on a public page**, turn on `activity` and `activityIdentity` in
`/admin/marketplace`. Both are off by default.

### 13. Storefront CMS — ✅ code, ⚙️ empty
Hero banners and campaigns at `/admin/campaigns` (drafts, revisions, restore, mobile artwork,
scheduling), coupons at `/admin/coupons`, pages at `/admin/pages`, home layout switches at
`/admin/marketplace`.

The approved home page reads from here: the hero headline and image come from the campaign, and the
red ribbon ("UP TO 40% OFF") is the **campaign subtitle** — type the offer line there. The combo
banner badge shows the real discount of an active coupon offer, and hides itself when none is live.

**Left to do:** create the first campaign with real artwork and the real offer line.

### 14. Catalogue, brands and FIFO stock — ✅ code
`/admin/catalogue` (brand-first add flow with inline brand creation, HSN, GST, price),
`/admin/taxonomy` (brands and nested categories), `/admin/inventory/receiving` (supplier, lot
reference, **total pieces**, owner cost approval → FIFO lot), `/admin/pricing` (confidential cost
and margin), `/admin/catalogue/import` (500-row CSV).

**Left to do:** enter real products, HSN, GST, tax-inclusive prices, counted opening stock and real
photographs. Nothing publishes without explicit owner approval in `/admin/catalogue/release`.

### 15. Staff stations — ✅ code
`/staff` sign-in, then `/staff/packer`, `/staff/dispatch`, `/staff/stock`. Packing needs an issued
invoice, a genuine label and a matching AWB before it can be confirmed; dispatch cannot mark
delivery or COD collection; stock sees no prices or customers.

**Left to do:** each employee registers a verified Supabase account, then the owner assigns the
UUID to one department in `/admin/staff`.

### 16. Bank / settlement import — ✅ code, ⛔ off
`/admin/bank` matches bank lines and Shiprocket COD remittance against orders.
**Left to do:** `FINANCE_SYNC_ENABLED=true` after the first real settlement arrives.

### 17. Returns, refunds, reverse pickup — ✅ code, ⛔ off
Return requests, inspection, credit notes (`/admin/credit-notes`), reverse shipment booking.
**Left to do:** `REVERSE_SHIPPING_ENABLED=true` and `REFUNDS_ENABLED=true`, plus the return
warehouse address block, after Shiprocket is live.

---

## 3. What was added in the 16 December 2026 phase

| Area | Change |
|---|---|
| Storefront UI | Approved layout rebuilt in real HTML/CSS — `src/app/approved.css`, `src/app/icons.tsx` |
| Cart | "Thank you for shopping" confirmation with **Open Cart** / **Checkout** / Continue shopping |
| Header | Customer **Sign In removed**; Track Order, Support and Cart instead |
| Tracking | Guest lookup by order number/AWB + mobile, live Shiprocket pull, courier portal auto-open |
| Live ticker | Owner-gated identity mode (migration 056) |
| Admin | Inline brand creation inside the add-product flow; out-of-stock + missing-HSN flags |
| Admin home | Links to Shipment tracking and to the Packing · Dispatch · Stock panel |
| Dev only | `PT_DESIGN_PREVIEW=1` offline preview catalogue and in-memory cart |

Tests: 319 pass (`npm test`), including 10 new ones in `tests/approved-storefront-flow.test.mjs`.
`npx next build` compiles.

---

## 4. Order to switch things on

1. `npm run db:migrate` — applies migrations 056 and 057.
2. Set `PT_ADMIN_EMAIL`, run `npm run admin:grant`, sign in at `/admin/login`.
3. Set `PT_TRACK_SECRET`.
4. `npm run email:test` — confirm Brevo delivers to a real inbox.
5. Add Shiprocket credentials → `/admin/integrations?check=1` → `SHIPROCKET_ENABLED=true`.
6. Choose the prepaid provider. Razorpay is ready today; Cashfree still needs its production
   checkout and webhook built.
7. Enter real catalogue, HSN, GST, prices, stock lots and photographs.
8. Create the first campaign banner and, if you want one, a coupon offer.
9. Create staff accounts and assign departments.
10. Approve GST/billing policy, package profiles and delivery zones.
11. `/admin/launch` — open live checkout, last.
12. Optional, after a consent decision: turn on the identity ticker in `/admin/marketplace`.

`npm run automation:configure` lists whatever is still missing, by variable name only — it never
prints a secret.
