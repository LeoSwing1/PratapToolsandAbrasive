# Master 34 — modified files

## Added

- `src/lib/request-deadline.ts` — bounded fetch for every Supabase request
- `src/lib/invoice-document-core.ts` — structured GST invoice model, amount in words, financial year
- `src/lib/invoice-pdf-branded.ts` — branded A4 invoice renderer
- `src/lib/gst-register-core.ts` — GST register aggregation and CSV export
- `src/app/admin/billing/gst-bills/page.tsx` — owner GST bills register
- `src/app/api/admin/gst-register/route.ts` — GST register CSV export
- `supabase/migrations/061_sandbox_pre_order_isolation.sql`
- `tests/request-deadline.test.mjs`, `tests/invoice-document.test.mjs`, `tests/gst-register.test.mjs`
- `docs/master34/UPGRADE.md`, `docs/master34/VERIFICATION.md`, `docs/master34/MODIFIED_FILES.md`

## Changed

- `src/lib/cashfree-checkout-core.ts` — added `customerCheckoutMode`; sandbox is never customer-facing
- `src/lib/cashfree-lab-core.ts` — `prepaidAvailable()` now requires the production environment
- `src/app/api/checkout/route.ts` — isolation gate documented and asserted ahead of `place_order_v3`
- `src/lib/db.ts` — both Supabase clients bounded by a deadline
- `src/app/brand-loader.tsx` — full-viewport overlay with inline fallback styles
- `src/app/loading.tsx`, `src/app/route-skeletons.tsx` — route loading states cover the viewport
- `src/app/api/customer/invoice/[id]/route.ts`, `src/app/api/admin/invoice/[id]/route.ts` — serve the branded invoice
- `src/app/admin/page.tsx` — GST bills link
- `src/app/mobile-33.css`, `src/app/workspace.css` — loader and register styling
- `scripts/db-migrate.mjs`, `scripts/build-install-sql.mjs`, `supabase/FRESH_INSTALL.sql`, `package.json`

## Test files changed, and why

No test had its intent weakened.

- `cashfree-checkout.test.mjs` — asserted that sandbox credentials made prepaid available. That
  was the audit finding. It now asserts the opposite, plus that approved production credentials
  do make it available.
- `payment-environment-isolation.test.mjs` — the route no longer derives sandbox from the
  adapter's mode, because a customer payment can only be production; it asserts the new assertion.
- `terminal-commission.test.mjs`, `launch.test.mjs` — migration count 60 → 61.

## Not changed

- The 60 earlier migrations, byte for byte.
- `.env.local`, the Git repository and the deployment branch.
- Master 33's mobile overhaul, header, breakpoint results and launch control centre.
- The approved navy / red / white design, the logo, and the Bharat Infotechs credit.
