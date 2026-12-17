# Master 35 — modified files

## Added

- `src/lib/migration-manifest.ts` — **generated**; the single source for the expected schema version
- `scripts/sync-migration-manifest.mjs` — regenerates it; `--check` fails when stale
- `src/lib/purchase-entry-core.ts` — purchase validation, landed cost, GST and margin
- `src/lib/commissioning-sheet-core.ts` — Excel export and import rules
- `src/app/admin/inventory/purchases/` — register, entry shell, workspace, new/edit pages
- `src/app/admin/commissioning/` — commissioning wizard and bulk picker
- `src/app/api/admin/commissioning-sheet/route.ts` — sheet export and import
- `supabase/migrations/062_supplier_purchase_workspace.sql`
- `supabase/migrations/063_commercial_commissioning.sql`
- `tests/purchase-entry.test.mjs`, `tests/commissioning-sheet.test.mjs`, `tests/migration-manifest.test.mjs`
- `docs/master35/UPGRADE.md`, `docs/master35/VERIFICATION.md`, `docs/master35/MODIFIED_FILES.md`

## Changed

- `src/lib/launch-core.ts` — expected migration count now read from the manifest
- `scripts/build-install-sql.mjs` — validates against the manifest instead of a written-in number
- `scripts/db-migrate.mjs` — adoption markers for 062 and 063
- `src/lib/invoice-document-core.ts` — tax summary is the sum of the printed lines; seller contact
  prefers what the invoice snapshotted
- `src/app/admin/page.tsx` — Commissioning and Supplier purchases links
- `src/app/workspace.css` — purchase and commissioning styling
- `supabase/FRESH_INSTALL.sql`, `package.json`

## Test files changed, and why

- `invoice-document.test.mjs` — the fixture's `order.tax_paise` did not match its line taxes, which
  is one of the audit defects. Corrected, and the line-sum invariant is now pinned.
- `launch-control-centre.test.mjs` — asserted "58 of 59" literally. Now reads the manifest.
- `terminal-commission.test.mjs`, `launch.test.mjs` — migration count 61 → 63.

## Not changed

- The 61 earlier migrations, byte for byte.
- `.env.local`, the Git repository and the deployment branch.
- The approved storefront, Master 33's mobile work, and the Bharat Infotechs credit.
