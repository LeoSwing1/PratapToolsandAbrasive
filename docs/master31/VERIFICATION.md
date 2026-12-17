# Master 31 verification

Executed in an isolated Linux build environment with **no database, no provider credentials and
no network access to Supabase, Cashfree, Shiprocket or Brevo**. No client data was touched and no
live provider account was contacted. Windows behaviour is asserted by test, not by running on
Windows.

## Automated

| Check | Result |
|---|---|
| TypeScript `tsc --noEmit` | Passed |
| Node regression suite | **354 / 354 passed** (330 inherited + 24 new) |
| Next.js production build | Passed — 40/40 static pages generated |
| Dead internal links across all 97 routes | 0 |
| Horizontal overflow on 8 public pages at 1280px | 0 |
| POSIX shell commands in the test suite | 0 (asserted by test) |

New suites: `tests/mega-menu.test.mjs` (7), `tests/page-audit.test.mjs` (5),
`tests/photo-intake.test.mjs` (6), `tests/storefront-motion.test.mjs` (6).

## Browser (headless Chromium)

Navigation, measured against an isolated harness reproducing the live catalogue shape
(five top categories, sub-categories on one of them, six brands). The harness route was removed
before the final build and is not shipped.

| Assertion | Result |
|---|---|
| Hover opens the panel; hovering another trigger swaps it | Pass |
| Panel closes when the pointer leaves the bar and panel | Pass |
| ←/→ move between triggers; Enter/↓ moves focus into the panel | Pass |
| Escape closes the panel and returns focus to its trigger | Pass |
| 12 brands render with 0 clipped links and no page overflow | Pass |
| Panel height follows content: 180px (All), 148px (lean category), 273px (category with products) | Pass |
| Empty columns in any panel | 0 |
| Mobile sheet at 390px: expands in place, no sideways scroll, 0 clipped rows | Pass |

Storefront motion:

| Assertion | Result |
|---|---|
| Welcome screen covers the viewport with 6 power lines and a Skip control | Pass |
| Auto-dismisses, and does not replay on reload | Pass |
| Navigation progress bar appears during a route change | Pass |
| Reduced-motion context: no welcome screen | Pass |

Public pages after the fixes (`/`, `/shop`, `/track`, `/checkout`, `/enquire`,
`/reference-catalogue`, `/combos`, `/compare`): all render the brand font and surface, 0 runtime
errors, 0 horizontal overflow. `/combos` previously threw React error #441; it now renders.

## Not verified here — needs the live environment

These are **untested**, not broken; nothing in this release claims otherwise.

| Area | Why |
|---|---|
| Any Supabase read or write | Database unreachable from the build environment |
| Cashfree sandbox | `CASHFREE_SANDBOX_CLIENT_ID` / `_SECRET` are empty in `.env.local`, and the adapter refuses to run outside development by design |
| Shiprocket | `SHIPROCKET_EMAIL` / `_PASSWORD` / pickup location / pincode are empty; `SHIPROCKET_ENABLED=false` |
| Brevo delivery | API key present, but no mail was sent from this environment |
| Printing, refunds, reconciliation | Depend on the above |
| Owner, staff and admin pages behind authentication | No owner account exists (`PT_ADMIN_EMAIL` empty) |
| Exact-model photograph matching against real files | 127 of 169 photographs do not exist yet |
| Windows execution | Asserted by test; not run on Windows in this environment |

## Genuine launch blockers

Ordered by what blocks revenue first.

1. **No working prepaid payment path.** `CHECKOUT_PREPAID_PROVIDER=cashfree`, but only an
   owner-facing **sandbox lab** exists (`cashfree_sandbox_runs`, development-only). There is no
   customer Cashfree session, return URL or webhook, and `prepaidAvailable()` returns true only
   for Razorpay. The checkout client loads Razorpay's script. **Today the shop can take COD only.**
   Razorpay is complete end to end and needs three keys; Cashfree needs the customer path built
   after merchant approval. This is a decision for the owner, not a code defect.
2. **Shiprocket not configured.** The full chain is implemented — serviceability, shipment, AWB,
   label, pickup, tracking, COD remittance — and has nothing to log in with.
3. **127 of 169 models have no photograph.** The intake workspace, matching rules and missing
   queue are ready; the photographs are not, and they cannot be sourced without the
   manufacturer's or distributor's written permission.
4. **No owner account.** `PT_ADMIN_EMAIL` is empty, so no admin screen has been exercised against
   real data.
5. **Migrations 056 and 057 are unapplied**, and `PT_TRACK_SECRET` is unset, so guest order
   tracking cannot run yet.
6. **Production payments intentionally disabled** pending PNB account verification and merchant
   approval, as instructed.

## Deliberately not changed

- `src/app/style.css` still carries generic element rules (`aside{position:fixed}`,
  `section:not(.hero){padding:35px 6%}`, an orange default `button`). Nine components use its
  `.button`, `.bar` and `.grid` classes, so removing it is a separate change with real blast
  radius. The two rules that caused visible harm were overridden instead.
- Source formatting. Most of the repository is written as near-minified single lines; new files
  are formatted normally, existing ones were edited in place rather than reflowed, so the diff
  stays reviewable.
