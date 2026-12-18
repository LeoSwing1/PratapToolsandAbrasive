# NEW PRATAP TOOL & ABRASIVE · Master 38

[Windows upgrade and first products](docs/master38/UPGRADE.md) · [Verification and launch checks](docs/master38/VERIFICATION.md)

Earlier notes below are historical. Use the Master 38 documents for current setup and provider status.

---

# Testing report — client requirements phase

## Executed in the development container

- `npm test`: 204 tests, 204 passed, 0 failed, skipped or cancelled. 195 pre-existing test cases retained; outdated static assertions updated to reflect taxonomy/checkout changes without removing their original security/behavior safeguards. Nine new cases cover independent taxonomy matching, parent/child rules, combined technical filters, exact paise and margins, GSTIN and approved state checks, invoice recipient and tax text, CSV preview rejection, privacy/publication and atomic GST checkout source guards. Many legacy and new tests are source assertions or pure behavior, not live integration tests.
- TypeScript syntax transpilation: 180 `.ts` / `.tsx` files, zero syntax diagnostics. This is not a project-wide strict typecheck.
- Strict TypeScript check of dependency-free `discovery-core.ts`, `gst-core.ts`, `catalogue-import.ts`, `invoice-lines.ts`: passed.
- Chromium isolated markup and stylesheet checks: home (no published products) and listing (synthetic fixture rows in a temporary renderer, not shipped as catalogue data), at 320, 390, 768, 1024 and 1440 CSS pixels; 10/10 no horizontal document overflow. Native dialogs opened, nested Hammers disclosure exposed the Rotary hammers listing link at all five widths on both pages. Harness transpiles actual TSX with stubbed React hooks/Next components; **not a running Next.js app**, no real React events, WebGL, checkout, data or browser session tested. Screenshots in separate output are from this harness, not a live store.
- Previous migrations 001–039 byte-for-byte equal to baseline ZIP. New migrations 040 and 041 added; fresh installer regenerated. Database migration ledger and earlier migration names unchanged.
- Original 17 client source files byte-for-byte equal to the input archive; source JSON unchanged. No live Supabase database connection, order insertion, product publication, emails, payment, shipping, label booking or print execution performed.

## Blocked / not verified

`npm view @supabase/ssr version --fetch-retries=0 --fetch-timeout=4000` failed `EAI_AGAIN` resolving registry.npmjs.org; npm cache empty. No full Next.js dependency-backed typecheck/build or actual PDF rendering possible here. PostgreSQL executable unavailable; SQL functions, migrations, permissions and staging test execution are unverified. Previously user verified older versions of database preflight, PDF and email submission; this does not verify new code. The staged test is prepared, not executed. Real checkout, browser authentication, Realtime and external APIs require local verification.

## Local acceptance — Windows CMD, existing installation

Stop running worker/app, back up database and source, preserve `.env.local` and SSL certificate. Extract master at existing project root. Do not run full setup. If migration ledger is at 39, apply 040 and 041 only with existing migration command. Existing credentials remain unchanged.

```cmd
npm run db:migrate
npm run typecheck
npm test
npm run verify:pdf
npm run build
npm run local:start
```

The last command is development app + worker startup. For production use the existing documented production start command after successful build. If dependencies already installed, no install is required. If build fails, stop and preserve exact error logs without credentials.

## Staging acceptance (separate disposable database only)

Apply same migrations to a dedicated staging project. Provision an authorized staging Owner. Use the existing staging verifier with private `PT_STAGING_SUPABASE_URL` and `PT_STAGING_DATABASE_URL` in that environment. Stop staging workers. Never run against production. `tests/staging/client_requirements.sql` adds rollback-only SQL checks for taxonomy, private pricing, selected draft creation, publication rejection, price audit, GST COD snapshot/replay and invoice destination guard. Earlier rollback-only tests remain. New SQL not executed in this environment.

```cmd
npm run verify:staging -- --confirm-disposable-staging
```

## Browser / operational acceptance checklist

- Owner creates/activates taxonomy and confirmed brand logos, selects a candidate, supplies real commercial details, uploads exact approved image and spec image, verifies preview rejects duplicate SKU, approves/publishes one product. Check independent category/brand filters across multiple brands, search by model and SKU, range and technical filters; use approved stock only. Revoke a brand/category and confirm it disappears from navigation.
- On Owner and Operations accounts, check private pricing route, private source endpoint and pricing tables cannot be accessed by Operations/guest. Operations retains picking, packing, printing, dispatch and stock functions.
- In staging, verify standard and GST checkout for COD and authorized sandbox prepaid, invalid GSTIN checksum, billing and delivery same approved state and distinct addresses, reject cross-state bill-to/ship-to, verify actual GST totals and PDFs (including standard and business variants), order replay and invoice idempotency. Verify email delivery separately from provider acceptance.
- Confirm storefront stock updates and order synchronization on separate browsers, cart animation and drawer, logo splash, focus/keyboard menu and mobile experience. Verify courier pickup/labels only with authorized provider sandbox or controlled live test. Check real printing hardware only after inspection.
- Existing isolated training worker remains available but is not a real storefront checkout test. No fake successful production provider responses.

## Master.9 advanced operations increment
Latest tests and limitations: `docs/advanced-operations/TESTING_EVIDENCE.md`. 213 offline tests passed, 187 source syntax checks, five standalone strict helper checks. Migration 042 not executed, full application compilation and physical printer/provider verification pending. Refer to latest audit rather than previous phase counts.

### Merchant profile continuation
228 Node tests passed, 195 TypeScript files passed syntax transpilation. New rollback-only merchant profile SQL test prepared but not executed; dependency-backed compilation blocked by unavailable @supabase/ssr. See `docs/merchant-readiness/` for the actual test output, commissioning instructions and limitations. No live merchant profile, billing approval or provider status was changed.

### Master.12 verification

237/237 Node tests passed (mocked provider responses and source assertions included), 199 TypeScript source files syntax checked, three financial/payment helpers independently strict typechecked. Full dependency resolution failed EAI_AGAIN on @supabase/ssr; full build and staging migration not executed. No live provider, printer or deployment operations. See `docs/transaction-phase/TESTING.md` and test output.

## Universal printing phase
246/246 Node tests, focused printing 18/18, 204 TS syntax checks, 2 strict helper checks. Migration 046 staging, dependency-backed compile and actual PDF generation/physical hardware unverified; see `docs/universal-printing/TESTING_REPORT.md` and transcripts. No external actions.

## Approved storefront phase
See `docs/approved-storefront/TESTING.md`, `NODE_TEST_OUTPUT.txt` and `ISOLATED_LAYOUT_RESULTS.json`. Isolated render checks are not Next.js browser acceptance or production performance measurements. No live provider operations, database migration or deployment were performed.

## Master .16 update
See `docs/merchandising-phase/` for actual command transcripts. 270/270 offline tests passed, 219 TS source files passed syntax checks, three helper modules passed independent strict typecheck. Full typecheck, build, PDF rendering, browser and database execution are not verified. New rollback-only staging SQL included.

## Mobile overhaul
273 regression tests passed; 20 isolated Chromium source layout checks at all ten requested widths. Full build, live interactions and authenticated mobile audit remain unverified. See `docs/mobile-overhaul/TESTING.md`.

## Master 30 (guided admin errors)
330/330 regression tests, 6/6 isolated Chromium interaction checks, standalone TypeScript and production build passed. All 58 migration files and fresh install SQL unchanged. See docs/master30/VERIFICATION.md for scope and limits.
