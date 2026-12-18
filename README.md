# NEW PRATAP TOOL & ABRASIVE · Master 38

[Windows upgrade and first products](docs/master38/UPGRADE.md) · [Verification and launch checks](docs/master38/VERIFICATION.md)

Earlier notes below are historical. Use the Master 38 documents for current setup and provider status.

---

# Pratap Tools — commerce platform

**Start here:** [`docs/master31/UPGRADE.md`](docs/master31/UPGRADE.md) (what changed + Windows CMD
upgrade), [`docs/master31/VERIFICATION.md`](docs/master31/VERIFICATION.md) (what was tested, what
was not, and the genuine launch blockers), [`INTEGRATIONS.md`](INTEGRATIONS.md) (every provider and
its real configuration state).

**Master 32** — Cashfree customer checkout (sandbox-gated, fixture-tested) and the order
timeline. See [`docs/master32/UPGRADE.md`](docs/master32/UPGRADE.md). 382/382 tests.

**Master 31** — hover mega menus, cinematic welcome screen, branded route loading, offers filter
fix, outage-vs-empty states, upgraded photograph intake. 354/354 tests, clean build, no new
migration (058 remains current).

---

# Latest cumulative update — 1.0.0-master.15

See `docs/final-readiness/IMPLEMENTATION_REPORT.md`, `DEPLOYMENT.md`, and actual verification logs for the 11 December 2026 update. Only migration 048 is new. Full dependency-backed verification remains blocked in the preparation environment; use the existing Windows commands with preserved local configuration.

# Master project — Client catalogue review

Client handover received 2026-12-09: 169 candidates / 197 source records. Open `/admin/catalogue/handover` as Owner after `npm run typecheck && npm run local:start`. No new migration; if earlier migrations 037–039 have not been applied, use `npm run db:migrate` once. Keep `.env.local` and SSL certificate.

- `private-catalogue/` holds the supplied JSON and CSV references and original handover notes, excluded by `.gitignore`. Do not move these to `public/` or force-add them to Git. Source PDFs and screenshots remain in the client's original archive, not in this master. The review page is owner-only and requires this private directory on the server; it is not a public catalogue or a seed file.
- Candidates are reviewed against all existing product rows (including drafts), using SKU and model/variant text matching. This is conservative heuristic screening, not proof of identity. Same-SKU creation is guarded atomically by existing `import_catalogue_drafts`; simultaneous submissions with different SKUs but identical model are not transactionally deduplicated. Resolve matches manually.
- No source price is adopted as an online selling price. Enter approved GST-inclusive price, tax, HSN and counted opening stock explicitly. Unknown brands must be confirmed. Owner approval creates one unpublished draft via the existing audited stock import RPC. Product photos, structured specifications, warranty, measured package profiles and launch approvals still need owner review in the existing screens.
- Private source information is not uploaded, deployed, or made public by this update. If deploying the review desk, provision the private file separately on the server. Do not publish products or activate checkout before real client approvals. No actual database writes were executed during development.

# Pratap Tools — master project: departmental operations

**Upgrade an existing installation:** stop app/worker, extract at root, preserve `.env.local`, CA certificate, seed data and uploads. Run `npm run db:migrate` (applies only new migration 037, no administrator recreation), `npm run typecheck`, `npm run local:start`. All previous 36 migrations remain unchanged. No new dependencies.

- Owner: `/admin/login`, manage staff at `/admin/staff`. Each employee registers a separate verified Supabase account; owner assigns its UUID to one department. Never grant admin rights to staff. Existing legacy report-only staff remain separate until assigned.
- Packer `/staff/packer`: eligible order item/quantity pick list, actual measurements, pack confirmation only after issued invoice, carrier label and matching AWB. No customer identity or finance in packer queue. Pickup job queued once.
- Dispatch `/staff/dispatch`: eligible AWB shipments, address, collection amount, genuine label, issued invoice, manifest, cover-sheet PDF; can prepare documents before packing. Physical handover requires packed parcel, booked pickup, manifest and matching AWB; does not mark delivery or COD collection. Dispatch can prepare documents when automatic printer is unavailable.
- Stock `/staff/stock`: sellable inventory and own adjustment requests; owner reviews exact current stock, stale requests rejected. Existing order reservations must not be deducted again. No prices or customers in stock workspace.
- Real carrier operations remain enabled only through approved business policies and configured live providers. Measured parcels still need approved courier policy / profile or owner approval. No invented AWB or invoices are stored.
- Local test lab: add `PT_WORKFLOW_TEST_ENABLED=true` to `.env.local`, restart in dev mode, sign in as owner, visit `/admin/workflow-test`. Switch simulated actors and advance COD/prepaid scenarios. Dummy API `0000000000` is simulation-only; do NOT replace real keys with it. Lab state is volatile, separate from business data. No real printer, payments, emails, shipping or database writes. Download clearly marked test text or a PDF rendered by the existing PDF engine; neither is a tax invoice or courier label. `npm run test:workflow` runs deterministic offline tests. SQL permission and lifecycle checks require separate staging.

## Previous master documentation (historical)

# Pratap Tools — Master Project / Automation update

This complete master archive includes the previous storefront, branding, admin, transactional checkout and all automation integrations. Extract at the existing project root, preserving `.env.local`, the Supabase CA certificate, actual seed files and any local uploads. There are no new database migrations; all 36 historical migrations are byte-for-byte unchanged.

## Upgrade an already commissioned local installation

Stop the app and worker (Ctrl+C), extract the complete archive, replace project files, then run `npm run typecheck`. For existing installations do **not** rerun setup, recreate the administrator or reset the database. Start the app and worker together with `npm run local:start`. This performs read-only preflight first. For production: `npm run typecheck && npm run build && npm run local:start -- --production`.

## Enable automation features

1. Run `npm run automation:configure` to list missing configuration by variable name only. This is a local read-only command. Never paste actual provider secrets into chat or include them in the ZIP.
2. In the admin panel `/admin/integrations?check=1`, run the read-only provider connection tests, and separately verify payment webhooks, WhatsApp templates/recipient opt-in, email inbox delivery, courier operations and physical printing as applicable. The diagnostic covers existing Razorpay, Shiprocket and Brevo adapters; it does not certify external transactions.
3. Stop the server and worker. `npm run automation:configure -- --enable-ready` offers switches whose credentials are present and have valid basic formats. Select exact flag names or ALL for the eligible list, only after provider tests and client authorization; enter ENABLE when asked. The command changes only selected feature switches in the local `.env.local`. It does not grant consent, modify credentials, create orders or activate checkout. Dependent flags must be enabled together with their required parent. Restart to load the updated environment.
4. Open `/admin/automation`. Review the feature prerequisite table, worker heartbeat, run history and queue. Approve GST/fee policies in `/admin/settings`, actual package profiles in `/admin/fulfillment`, and use **Enable eligible database policies** only after testing/approval. The existing manual policy controls and Run processing cycle remain available. `/admin/launch` controls live checkout independently and requires approved catalogue, zones and billing.

## Worker and request changes

- Correct independent counters: completed, idle, disabled, checked, failed, review, busy, pending and skipped/deferred. Unsent consent-invalid messages are not marked completed.
- Adaptive idle/error backoff with a 30-second active default and maximum 90-second interval. Use `PT_SCHEDULER_INTERVAL_MS`, `PT_SCHEDULER_MAX_IDLE_MS`, `PT_WORKER_HEARTBEAT_MS` and `PT_WORKER_LOG_LEVEL=normal|verbose|quiet`. Default normal emits a concise summary on changes/work or periodic heartbeat, not every full report. Verbose emits step details; quiet retains periodic heartbeat and important outcomes. Next.js development request logs omit the worker endpoint except in verbose mode. Other request logs and errors remain enabled. The worker writes full cycle history to the existing `automation_runs` table.
- Guest storefront and checkout derive authentication from the verified server cart response, skip authenticated preferences requests and private realtime subscriptions, and avoid repeating cart creation writes. Optional guest preferences GET returns only anonymous empty preferences; wishlist mutations still require a verified customer and same-origin checks. Realtime subscribers retain fallback recovery polling (15 seconds if disconnected; 60 seconds if connected), visibility guards and focus/online recovery. HTML smooth-scroll attribute resolves the reported Next.js warning.
- Provider readiness is a configuration check, not proof of successful transactions. Billing, shipping, refunds, financial matching, messaging consent and physical measurements remain guarded. Cart recovery requires a public HTTPS origin; it is intentionally disabled on localhost. Existing provider credentials and all live records are untouched.

## Verification in this build

165 Node tests passed, 147 TypeScript sources passed transpilation syntax checks, and all existing 36 SQL migrations were preserved. Full dependency-backed TypeScript checking, Next.js production compilation, live browser/API testing and external provider transactions were not executed in this environment: npm offline installation failed for uncached `@supabase/ssr`. Run local typecheck/build and provider staging checks before commercial activation.

---

# Pratap Tools — Master Project

Developed by Bharat Infotechs. Complete consolidated source distribution, including the latest storefront, approved supplied logo, tool photography references, administrator workspace, customer accounts, commerce backend, 39 migrations, automation worker and Windows print agent. No separate patches are required.

## Existing installation (Windows CMD)

1. Stop the application and automation worker. Back up your project, `.env.local`, SSL certificate and actual seed data. Extract this ZIP directly into `C:\CURRENT-PROJECTS\pratap-ecom`, replacing the included files. The ZIP does not contain your `.env.local`, database certificate, installed dependencies or client seed data.
2. Keep the existing database and administrator. Run `npm run db:migrate` to apply any missing migrations through 039; **do not run setup again**. Dependency versions have not changed from the previous master backend package.
3. From the project root, run:

```cmd
npm run typecheck && npm run build && npm run local:start -- --production
```

`local:start` checks the existing database configuration and starts both the built application and its authenticated worker. It does not provision administrators or apply migrations. It requires `APP_ORIGIN` to be a local HTTP origin and a valid existing `CRON_SECRET`. Do not also start a second worker. For development instead, use `npm run local:start` without the production flag. Stop with Ctrl+C.

If dependencies are absent, run `npm install` first. Only a genuinely fresh or not-yet-commissioned database needs `npm run setup` (see [terminal setup](docs/TERMINAL_SETUP.md)). Never execute the fresh SQL installer against an existing live database.

## Main routes

- Storefront: http://localhost:3000/
- Shop: http://localhost:3000/shop
- Enquiries: http://localhost:3000/enquire
- Account: http://localhost:3000/account
- Admin: http://localhost:3000/admin
- Catalogue: http://localhost:3000/admin/catalogue
- Operational worklist: http://localhost:3000/admin/worklist
- Integrations: http://localhost:3000/admin/integrations?check=1

## Included systems

- Supabase Auth, PostgreSQL transactions, RLS, Storage, realtime invalidation, revision-backed cart, customer accounts and inventory.
- Latest brand-specific storefront, search, product departments, brand discovery, variants, campaigns, wishlist, checkout and customer tracking. Repair, spare-part and bulk-order enquiries prepare a customer-reviewed WhatsApp message; these are not persisted service tickets.
- Razorpay prepaid checkout, COD, discounts, approved GST billing, PDF invoices, eligible prepaid credit notes, Shiprocket shipping, tracking and returns.
- Brevo email, optional Meta WhatsApp templates and consent, cart reminders, daily owner reports, 21 rotating worker queues, Windows print agent.
- Financial records, evidence-based bank matching and aggregate allocation, Excel exports, combined Operations access, audited settlement corrections.

## Verification and launch gates

The user reported all 36 migrations applied, administrator verified, Brevo test accepted, 152 tests passed and actual PDF regression passed on the earlier backend installation. The reported TypeScript issues were patched, and the user subsequently showed a running storefront. This consolidated archive is not independently verified against the user's live environment. See [current status](docs/RELEASE_STATUS.md). Full dependency-backed build and provider/hardware flows still require local verification. No real payments, shipments or printing are triggered by assembling this archive.

No products, prices, reviews or orders are fabricated. Actual catalogue, HD client photographs, approved billing and delivery zones are necessary before checkout activation. Configure and test payment, shipping and WhatsApp credentials separately. Checkout and other external actions remain guarded by existing approval and enablement settings. Rotate any previously exposed credentials privately.

## Additional documentation

- [Original requirements](docs/MASTER_DIRECTIVE.md)
- [Automation and partial-quantity credit notes](docs/RC13_AUTOMATION.md)
- [Windows printing](print-agent/README.md)
- [Historical development notes](docs/HISTORICAL_DEVELOPMENT.md) — historical only; use this README for current startup.

## Current release — Owner + one Operations account

Stop the server, back up the database and project, extract the full archive at the root, preserve `.env.local` and CA certificate. Run `npm run db:migrate`, `npm run typecheck`, then `npm run local:start`. No full setup. All previous migration files remain unchanged.

Migration 039 supersedes older staff permissions. It preserves identities and business/audit records, converts a single eligible enabled staff assignment to `operations`, or disables existing staff assignments if multiple are active so the owner can explicitly select one. It does not remove or modify administrator/customer identities. The database rejects a second enabled staff assignment. Legacy broad staff reporting grants are revoked. Owner retains business finance, price changes, staff management, automation settings and stock approval. Packing, dispatch and stock remain separate workstations but share the same verified Operations account. Stock changes remain requests for owner approval. Sign in at `/staff`; switch workstations without signing in again. Owner creates or assigns the account at `/admin/staff`. Use a unique authorized email and a private password of at least 12 characters (max 72 UTF-8 bytes). Existing users can be assigned by verified UUID. Disable the active assignment before replacing it. Do not grant employee admin access.

### Two-account training

Set `PT_WORKFLOW_TEST_ENABLED=true` in `.env.local` and restart the development server. In a separate browser profile sign in with the owner account at `/admin/workflow-test` and the Operations account at `/staff/training`. Owner creates a COD or prepaid scenario, places the synthetic order, and advances eligible simulated automation. Operator measures, acknowledges test printing, confirms packing with dummy AWB, records handover, and requests a stock adjustment from the same login. Owner advances pickup/delivery and approves stock requests. Audit entries preserve the authenticated actor and specific task role. Wrong scans, stale updates and unauthorized owner actions are rejected. Test tables are isolated; no live provider calls, real stock changes or physical print actions. Dummy marker `0000000000` must not replace real credentials. Training is disabled in production.

Offline: `npm run test:workflow` or `npm test`. Rollback-only SQL tests require a separate disposable Supabase staging project; they are not executed here. Full dependency-backed compilation, migration 039 and browser/provider testing remain to be verified locally.

## Master development update — automatic isolated workflow testing

This archive is cumulative. Extract into the existing project root; keep `.env.local`, your SSL certificate and existing database. No new migrations in this update (039 is still the latest). If 039 has not already been applied, run `npm run db:migrate` once. Do not repeat full setup.

### Local test scheduler

In `.env.local`, set `PT_WORKFLOW_TEST_ENABLED=true` and `PT_TRAINING_AUTO_ENABLED=true`. Keep `APP_ORIGIN=http://localhost:3000` and the existing `CRON_SECRET`. Start with `npm run typecheck` then `npm run local:start`. The dedicated training scheduler is started only for explicitly opted-in local development. It checks active synthetic scenarios every five seconds, advancing at most one provider transition per scenario each cycle. The UI may refresh more slowly; use Refresh queue as needed. It cannot run in production or contact external providers. `0000000000` is internal to the simulation, never a live credential.

1. Owner: create COD or prepaid scenario in `/admin/workflow-test`, then place the test order.
2. Operations: use another browser profile to sign into `/staff`, then `/staff/training`.
3. Prepaid capture is simulated automatically; measure the parcel when confirmed.
4. The test worker simulates invoice/AWB preparation; download the TEST ONLY document, acknowledge simulated printing, scan the test AWB and confirm packing.
5. The worker simulates pickup/manifest; record courier handover with the matching test AWB. Delivery is simulated automatically.
6. Submit stock adjustment and approve as owner. Review the owner audit. Worker actions record the scenario creator as authorizing owner and `worker` as actor role, not a human click. Compare-and-swap rejects stale commits. A revoked scenario creator's authorization blocks automatic progress.

Run `npm run verify:local` from a second CMD while the development server runs. This probes only local HTTP routes and rejects anonymous worker/document access; it does not prove employee authentication or live payment/shipping. Run `npm run test:workflow` for offline role and transition tests. Disable both test flags before production. Existing live worker is still separate and all real operations retain their existing approval and provider gates.

Owner and Operations sign-in now check permissions using the user returned by Supabase's successful password authentication, rather than immediately re-reading the new session cookies. Owner login distinguishes permission rejection and service failure from credential rejection. The existing role checks still apply on every protected workspace. Git ignores `.env.example` as requested, along with local certificates; the distributed ZIP still includes the blank reference template. If previously tracked, use `git rm --cached --ignore-unmatch .env.example` and commit the ignore change.

## Client requirements phase (master.8)

See `CLIENT_REQUIREMENTS.md`, `CATALOGUE_MAPPING.md`, `TESTING_REPORT.md` for acceptance, confirmed scope, and verification limitations. This version extends the previous master without changing migrations 001–039. New migrations: 040 (taxonomy, review workflow, confidential pricing and specification images), 041 (business GST recipient checkout). No environment credential changes.

Existing installations: stop server/worker, preserve `.env.local` and CA cert, extract into project root, run `npm run db:migrate` (only unapplied migrations), then `npm run typecheck`, `npm test`, `npm run verify:pdf`, `npm run build` and `npm run local:start` as needed. No full setup or reset. Keep catalogue source files and private price references local/owner-only; they are deliberately gitignored. Do not publish or activate checkout without real approved products and settings. Owner brand/category studio: `/admin/taxonomy`; price management: `/admin/pricing`; source approval desk: `/admin/catalogue/handover`. Business GST requires same approved billing/delivery state and checksum-valid approved seller/recipient GSTIN; external verification and cross-state bill-to/ship-to policy pending. Test actual providers separately.

## Master.9 — Advanced operations increment
See `docs/advanced-operations/REQUIREMENT_AUDIT.md` for the full 25-section status, not a claim of complete acceptance. Apply only migration 042 with `npm run db:migrate`, then `npm run typecheck && npm run local:start`. Preserve `.env.local`, SSL certificate and database. New owner routes: `/admin/print-centre`, `/admin/pricing`, `/admin/fulfillment`, `/admin/communications`. Registered printer migration requires actual station commissioning; existing shared-token mode still works while registry empty. Opt in to hourly reminders with `OWNER_INVENTORY_HOURLY_ENABLED=true` and existing owner email configuration. Cashfree checker is sandbox read-only, not a checkout replacement. FIFO/POS/batch COGS remain pending. No live transactions performed. Documentation and commissioning checklist under `docs/advanced-operations/`.

## Master 1.0.0-master.10 — client preview continuation
See `docs/client-preview/ACCEPTANCE_REPORT.md` for all 22 requirements and `docs/client-preview/PREVIEW_DEPLOYMENT.md` for safe Windows/Vercel commissioning. New receipt journal, offline pricing, thresholds and private source bucket require migration 043. These do not implement FIFO/COGS or POS. Owner review and product comparison use the same centralized catalogue. No new deployment yet. Preserve .env.local and all applied migrations. No full setup required.

## 10 December catalogue handover update
Latest supplied catalogue integrated into the private review desk, including eight Stellar candidates. All review keys, SKU proposals and 43 migrations preserved. See `docs/catalogue-update/UPDATE_REPORT.md`. No new migration or full setup for this update if schema 043 already applied. If private storage is configured, upload the approved new version and update the storage prefix per the deployment guide; local file changes alone do not change hosted catalogue data.

## Merchant profile and provider onboarding
This master adds migration 044 and the Owner-only `/admin/merchant` workspace. After staging verification run `npm run db:migrate` and then `npm run merchant:stage` to review and stage the local certificate-derived GST identity. This command authenticates the Owner and will not overwrite a different approved billing identity. The PAN-specific name remains private and separate; the surname discrepancy is informational only. No provider KYC is deemed verified or activated. See `docs/merchant-readiness/IMPLEMENTATION.md`. Do not commit `private-merchant/` or the master archive.

## Master.12 — transactional foundation

This update adds migration 045, receipt-linked FIFO lot tracking, a private order-cost evidence report, a retail quotation workspace and local-only Cashfree sandbox operations. See `docs/transaction-phase/CHANGELOG.md`, `TESTING.md` and `CASHFREE_SANDBOX.md`. POS sale completion and production Cashfree are not enabled. Do not apply migration 045 to the live database until a separate staging project has passed the rollback-only tests. Existing opening inventory is carried forward with unknown costs. Never use current prices to invent historical profit. Preserve `.env.local` and the SSL certificate; no full setup.

## Universal printing & digital billing (master.13)
Owner: `/admin/print-centre/profiles` extends the existing Print Centre. After staging migration 046, register and commission a station, select A (one AWB label printer, digital invoice), B (label + A4), or C (multiple commissioned label/A4 stations). Existing mode preserved until explicitly changed. The agent records per-claim routing and submission checksum; actual paper inspection remains manual. See `docs/universal-printing/COMMISSIONING.md` for Windows setup, hardware caveats and remaining requirements. `npm run test:printing` runs offline focused tests. No repeated full setup; preserve `.env.local`, SSL certificate and prior migrations. `npm run db:migrate` after staging verification. Full build/PDF/live validation and raw protocols are pending.

## Approved marketplace storefront
The supplied reference is now the locked visual target. See `docs/approved-storefront/` for the full requirements, visual spec, asset manifest, acceptance audit and test report. Apply migration 047 only after staging verification. Use `/admin/marketplace` for motion, privacy-safe activity and optional sections, `/admin/campaigns` for scheduled banners. Preserve existing `.env.local`, database certificate and local-only `private-merchant/gst-profile.json` (intentionally excluded from this archive). Do not run setup again. Full production compilation and provider commissioning remain mandatory before launch.

### Master .16 — campaign revisions and approved offers
Migration 049 adds campaign history, mobile art, coupon-linked campaigns, explicit technical SKU relationships and Owner date-range financial evidence. See `docs/merchandising-phase/IMPLEMENTATION_REPORT.md` for actual scope and verification. Existing invoice, reservation and provider implementations are unchanged. Run migration only after backup and separate staging verification; no full setup. Full Next.js build and live integration verification still pending.

## Master 17 — Mobile interaction overhaul
See `docs/mobile-overhaul/TESTING.md`. No new migrations or provider changes. Run the normal local verification chain, then `npm run verify:mobile` after optional Playwright installation.


## Master 27: supplier delivery and publication readiness
See `docs/master27/RELEASE.md`. Migration 055 is incremental. The combined Operations account can submit a multi-SKU physical delivery; the owner still approves each cost and receipt. Release uses checked snapshots and requires owner confirmation. Private price-sheet crops are unverified, not deployable assets.

## Master 29
See [release and installation notes](docs/master29/RELEASE.md). Existing installations must use the incremental migrator, not FRESH_INSTALL.sql.

## Master 30: guided catalogue validation
See [upgrade instructions](docs/master30/UPGRADE.md) and [verification](docs/master30/VERIFICATION.md). No new migration.
