# Master 33 — modified files

Generated 2026-12-17. Paths relative to the project root.

## Added

- `src/app/mobile-33.css` (20896 bytes)
- `src/app/brand-loader.tsx` (1369 bytes)
- `src/app/admin/launch/launch-board.tsx` (3504 bytes)
- `src/lib/photo-sourcing-core.ts` (9379 bytes)
- `scripts/fetch-approved-photographs.mjs` (6144 bytes)
- `supabase/migrations/059_launch_readiness_detail.sql` (3651 bytes)
- `supabase/migrations/060_payment_environment_isolation.sql` (3599 bytes)
- `tests/photo-sourcing.test.mjs` (7728 bytes)
- `tests/launch-control-centre.test.mjs` (5732 bytes)
- `tests/payment-environment-isolation.test.mjs` (2920 bytes)
- `tools/layout-harness/server.mjs` (9088 bytes)
- `tools/layout-harness/shots.py` (3309 bytes)
- `private-catalogue/MISSING_PHOTOGRAPHS_BY_BRAND.md` (11585 bytes)
- `docs/master33/UPGRADE.md` (3893 bytes)
- `docs/master33/VERIFICATION.md` (7378 bytes)
- `docs/master33/MODIFIED_FILES.md` (902 bytes)

## Changed

- `src/app/layout.tsx`
- `src/app/shop.tsx`
- `src/app/route-progress.tsx`
- `src/app/route-skeletons.tsx`
- `src/app/loading.tsx`
- `src/app/reference-catalogue/page.tsx`
- `src/app/reference-preview.tsx`
- `src/app/order/[id]/payment/page.tsx`
- `src/app/api/checkout/route.ts`
- `src/lib/launch-core.ts`
- `src/lib/invoice-lines.ts`
- `src/app/admin/launch/page.tsx`
- `src/app/workspace.css`
- `scripts/db-migrate.mjs`
- `package.json`
- `.env.example`
- `tests/launch.test.mjs`
- `tests/master25.test.mjs`
- `tests/master23.test.mjs`
- `tests/terminal-commission.test.mjs`
- `tests/approved-storefront-flow.test.mjs`

## Not changed

- The 58 historical migrations, byte for byte. `db:migrate` verifies them by checksum.
- `.env.local`, the Git repository and the deployment branch.
- The approved navy / red / white storefront design, the logo, and the Bharat Infotechs
  developer credit in the footer, login and emails.
- The Cashfree, Shiprocket, Brevo and print-agent integration code delivered in Master 32.

## Why each test file changed

Four existing tests asserted on source text that this release moved. None had its intent
weakened:

- `master23.test.mjs` — `referenceShoppingLinks(rows)` became `(rows|shown)` because the model
  catalogue is now paginated. The guarantee is unchanged: a reference model without an approved
  commercial listing still routes to an enquiry, never to a buy action.
- `terminal-commission.test.mjs` — migration count 58 → 60.
- `launch.test.mjs`, `master25.test.mjs` — the readiness row named `Razorpay` is now
  `Prepaid payment provider`, since Cashfree is the selected provider. The assertions are
  identical.
- `approved-storefront-flow.test.mjs` — now asserts that the add-to-cart dialog says
  "Added to your cart" and that "Thank you for shopping!" appears on the completed-purchase
  screen instead. It also newly pins the product name, price and quantity in the dialog.
