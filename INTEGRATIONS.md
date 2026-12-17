# Integrations — what is wired, what is configured, what is left

Two separate questions are kept apart throughout:

* **Code** — is the adapter written, tested and reachable from the UI?
* **Configured** — are real credentials present, is the feature switch on, has it been verified
  against the real provider?

Almost everything is code complete. Most providers are **not configured yet**. The configuration
column below reflects the `.env.local` audited on **16 December 2026**; that file is not shipped
in this archive, so confirm it locally with `npm run automation:configure`, which lists what is
missing **by variable name only** and never prints a secret.

Legend: ✅ done · ⚙️ code ready, needs credentials/switch · ⛔ not started · 🔒 owner decision

| # | Integration | Code | Configured | Verified live |
|---|---|---|---|---|
| 1 | Supabase database (58 migrations) | ✅ | ✅ | ⚙️ migrations 056–057 unapplied |
| 2 | Supabase auth | ✅ | ⚙️ `PT_ADMIN_EMAIL` empty — no owner account | ⛔ |
| 3 | Brevo email | ✅ | ✅ key, sender, from-address | ⚙️ no mail sent from here |
| 4 | Shiprocket | ✅ | ⛔ email, password, pickup location, pincode all empty; `SHIPROCKET_ENABLED=false` | ⛔ |
| 5 | Cashfree | ⚙️ owner sandbox lab only | ⛔ client id/secret empty | ⛔ |
| 6 | Razorpay | ✅ complete end to end | ⛔ all three keys empty | ⛔ |
| 7 | WhatsApp Cloud API | ✅ | ⛔ empty, `WHATSAPP_ENABLED=false` | ⛔ |
| 8 | Print agent | ✅ | ⛔ `PRINT_AGENT_ENABLED=false`, token empty | ⛔ |
| 9 | GST invoicing | ✅ | ✅ runs in the database | ⚙️ needs owner billing approval |
| 10 | Scheduler / worker | ✅ | ✅ `CRON_SECRET` set, 30 s interval | ⚙️ not running here |
| 11 | Guest order tracking | ✅ | ⛔ `PT_TRACK_SECRET` unset, migration 057 unapplied | ⛔ |
| 12 | Live purchase ticker | ✅ | 🔒 off by default, migration 056 unapplied | 🔒 consent decision |
| 13 | Storefront CMS (banners, campaigns, coupons) | ✅ | ✅ | ⚙️ no campaign created yet |
| 14 | Catalogue, brands, HSN, FIFO lots | ✅ | ✅ | ⚙️ owner enters real data |
| 15 | Staff stations (packer / dispatch / stock) | ✅ | ✅ | ⚙️ no staff accounts yet |
| 16 | Bank / COD settlement import | ✅ | ⛔ `FINANCE_SYNC_ENABLED=false` | ⛔ |
| 17 | Returns, refunds, reverse pickup | ✅ | ⛔ both switches false | ⛔ |
| 18 | Photograph intake workspace | ✅ | ✅ | ⚙️ 127 of 169 photographs missing |

## The payment situation, in plain terms

`CHECKOUT_PREPAID_PROVIDER=cashfree`, but what exists for Cashfree is an **owner-facing sandbox
lab** (`cashfree_sandbox_runs`, gated to `NODE_ENV=development`) for proving the provider
responds. There is **no customer-facing Cashfree path**: no payment-session creation, no return
URL, no webhook. `prepaidAvailable()` returns true only for Razorpay, and the checkout client
loads Razorpay's script. So prepaid checkout is currently hidden and **the shop can take COD
only**.

Two ways forward:

* **Razorpay** — complete in code today. Add `RAZORPAY_KEY_ID`, `RAZORPAY_KEY_SECRET`,
  `RAZORPAY_WEBHOOK_SECRET`, register the webhook at `<APP_ORIGIN>/api/payments/webhook`, set
  `CHECKOUT_PREPAID_PROVIDER=razorpay`. Roughly a day including testing.
* **Cashfree** — after PNB verification and merchant approval, the customer path still has to be
  built: order + session creation, return handling, signed webhook with idempotency, and the
  success / failure / pending / retry screens, mirroring the existing Razorpay webhook. The
  sandbox adapter (`src/lib/cashfree-sandbox.ts`) already has the HTTP client, idempotency keys,
  amount matching and evidence validation to build on.

Production payments stay disabled either way until merchant approval, as instructed.

## Order to switch things on

1. `npm run db:migrate` — applies 056 and 057.
2. Set `PT_ADMIN_EMAIL`, run `npm run admin:grant`, sign in at `/admin/login`.
3. Set `PT_TRACK_SECRET`.
4. `npm run email:test` — confirm Brevo reaches a real inbox; check SPF/DKIM on the sending domain.
5. Add Shiprocket credentials → `/admin/integrations?check=1` → `SHIPROCKET_ENABLED=true`. Test one
   low-value order before enabling `AUTO_PICKUP_ENABLED` or `CHECKOUT_REQUIRE_LIVE_SERVICEABILITY`.
6. Choose the prepaid provider and complete it.
7. Enter real catalogue, HSN, GST, prices, counted stock and photographs.
8. Create the first campaign banner; the hero ribbon text is the campaign **subtitle**.
9. Create staff accounts and assign departments in `/admin/staff`.
10. Approve GST/billing policy, package profiles and delivery zones.
11. `/admin/launch` — open live checkout, last.
12. Optional, after a consent decision: enable the identity ticker in `/admin/marketplace`.
