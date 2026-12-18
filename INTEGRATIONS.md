# NEW PRATAP TOOL & ABRASIVE · Master 38

[Windows upgrade and first products](docs/master38/UPGRADE.md) · [Verification and launch checks](docs/master38/VERIFICATION.md)

Earlier notes below are historical. Use the Master 38 documents for current setup and provider status.

---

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
| 5 | Cashfree | ✅ customer checkout built (session, return, signed webhook, refunds, outcome screens) | ⛔ sandbox client id/secret empty | ⛔ fixtures only |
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

Cashfree is the selected provider and the **customer checkout path now exists**: payment-session
creation, SDK handoff, return-URL verification, signed webhook, refunds and the paid / pending /
failed screens. It is gated to the sandbox by `checkoutMode()`, which needs
`CASHFREE_CHECKOUT_ENABLED=true` plus sandbox credentials, and will only ever reach production
when live credentials exist **and** `CASHFREE_PRODUCTION_APPROVED=true` — two separate switches.

What is missing is **credentials**: `CASHFREE_SANDBOX_CLIENT_ID` and `_SECRET` are empty, so not
one call has been made to Cashfree from any environment. The protocol is covered by 20 fixture
tests that assert the request shape and reject bad responses, but a fixture is not a connection.

To take the first real sandbox payment: add the two sandbox keys and `APP_ORIGIN`, set
`CASHFREE_CHECKOUT_ENABLED=true`, register the webhook at
`<APP_ORIGIN>/api/payments/cashfree/webhook`, and place a test order. Production stays off until
PNB verification and merchant approval, as instructed.

Razorpay remains wired and unused; nothing falls back to it while Cashfree is selected.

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
