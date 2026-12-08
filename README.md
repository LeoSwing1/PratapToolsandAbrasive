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
