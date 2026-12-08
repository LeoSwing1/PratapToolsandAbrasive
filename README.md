# RC13 — Commerce execution and verification

See [RC13 automation notes](docs/RC13_AUTOMATION.md). Run `npm install && npm run setup` after preserving `.env.local`. New migrations 034–036 extend partial-quantity credit notes, settlement repair and measured packing profile reuse. Setup includes a real PDF regression gate.

## Current release — RC12 (extended commerce automation)

Run `npm install && npm run setup` with your existing `.env.local`. Migrations 029–033 are applied automatically. See `docs/RC12_AUTOMATION.md` for customer WhatsApp consent and verification, mixed-cart profiles, aggregate allocation, credit-note issuance and verification limits.

## Current release — RC11 (automation execution)

Run `npm install && npm run setup` with your existing `.env.local`. Migration 028 is applied automatically. See `docs/RC11_AUTOMATION.md` for worker behavior, owner daily reports and verification limitations.

# Pratap Tools — Integrated Commerce / RC5

Developed by Bharat Infotechs. Live Next.js / Supabase storefront, account portal and administration workspace with database-backed checkout, inventory, Razorpay, COD, Shiprocket, GST billing, Brevo notifications, Windows printing, finance, returns and persistent automation. No demo route or fake business records.

## Commission the platform (Windows CMD, Node 22.16+)

Extract into the existing RC4 project folder, preserving `.env.local`, or copy that file privately into a clean project folder. From the root:

```cmd
npm install && npm run setup
```

The terminal utility fills missing API configuration, prompts for the Supabase database connection, applies migrations with transactional history, provisions the authorized administrator, optionally imports actual approved seed files, runs preflight/tests/typecheck/build, then starts Next.js and its authenticated automation worker. It stops on failures. Fresh databases need no manual SQL Editor work. Existing installations created using manually applied SQL require one explicit adoption of the verified migration version; see the guide below.

- Storefront: http://localhost:3000
- Admin: http://localhost:3000/admin
- Operational worklist: http://localhost:3000/admin/worklist
- Integration diagnostics: http://localhost:3000/admin/integrations?check=1

## Documentation

- [Terminal commissioning, seed inputs and activation](docs/TERMINAL_SETUP.md)
- [Release status and remaining integrations](docs/RELEASE_STATUS.md)
- [Live synchronization and verification](docs/LIVE_SYNC_RC4.md)
- [Prior verification evidence](docs/RC3_VERIFICATION.md)
- [Windows physical print station](print-agent/README.md)
- [Original development requirements](docs/MASTER_DIRECTIVE.md)

SQL migrations live in `supabase/migrations/`; a fresh SQL fallback is included for reference. `seed-data/` contains empty input templates only. Checkout remains disabled on fresh installation until approved real data and staging acceptance. Never commit credentials, invent stock or GST rules, or enable live external services before testing. Full compilation, live database migration and provider/hardware verification have not been completed in the authoring environment.

## RC4 — live synchronization and obsolete-route cleanup
Stop the old dev server (Ctrl+C), extract this release into the existing project root, preserve `.env.local`, then run `npm install && npm run setup`. Existing tracked migrations are applied automatically; only migration 018 is new. If commissioning a database with an untracked migration history, use the verified baseline option described above. `npm run clean:obsolete` removes only the known discontinued demo paths and invalidates `.next` when those paths existed. It does not delete business data, seed files or credentials. Requests to old demo URLs redirect to the real storefront or admin. Restart any VS Code preview at `/` rather than `/demo`.

Supabase is the authoritative source. Catalogue/admin/customer invalidation streams use RLS-protected events, authorized reads, automatic reconnect and 15-second fallback refresh while the page is visible. The checkout and cart APIs use database revisions; stale writes receive HTTP 409. Verified signed-in customers use a separate shared account cart on all devices. Guest carts are persisted in PostgreSQL and identified by an HTTP-only cookie; they are not automatically merged into an account. Guest orders continue to use the original guest tracking cookie. No app-level localStorage/sessionStorage business data; auth/guest identity cookies and temporary form/render state remain necessary. Checkout retains an exact retry identifier derived from the database revision. Existing integrations and activation safeguards remain unchanged. No live provider testing has been performed for this release.

## RC5 storefront redesign

The public stylesheet is now isolated in `src/app/storefront.css`. The homepage, product catalogue, product detail, cart, search, account and checkout share a navy / copper design system. Actual product photography from Supabase is used when provided. The WebGL orbital shader is decorative, with an offline CSS fallback, pointer response and bounded frame rate. No new database migration or dependencies are required. See `docs/STOREFRONT_RC5.md` for verification and limitations.

## RC6 — motion and design refinement

Use `npm install && npm run setup` from the project root. The setup applies migration 019 (approved brand media) automatically to a tracked installation. Do not overwrite `.env.local`. In Storefront content, administrators may add a direct, stable HTTPS MP4/WebM asset URL (including approved exports from Higgsfield) and optional poster image URL. No third-party generation service or paid credits are required; the procedural shader is the default. Actual product photography must be supplied through the catalogue. Video pauses when offscreen, when the page is hidden, or when the visitor selects Pause motion; reduced motion uses a static fallback. The storefront uses actual catalogue categories as an interactive hero fallback. New navigation and gallery controls retain all live commerce endpoints.

## RC7 — live merchandising and campaign studio

Run `npm install && npm run setup` with the existing `.env.local`; setup applies migration 020 automatically. In `/admin/campaigns`, create, enable, edit or disable promotional campaigns. Set start/end times in IST and priority; choose a published product, category or whole catalogue. Existing campaigns and categories support direct JPEG/PNG/WebP upload to Supabase Storage (4 MB), or approved HTTPS URLs. MP4/WebM motion assets use approved direct media URLs. No paid asset generation is initiated. Brand films can also be set in `/admin/content`; the approved logo triggers a non-blocking 1.5-second masked reveal once per page load. No fictitious campaigns, products, reviews, or discounts are seeded. Campaigns refresh through existing Realtime invalidations and polling; dates are evaluated on server refresh. Trending ranks gross delivered quantities in the last seven days based on recorded delivery events; most purchased ranks historical gross delivered quantities. Only published in-stock products appear. Returns are not deducted, and COD delivery does not prove remittance. With no eligible data, the sections stay hidden. All existing payment, fulfillment, invoice, printing, notification and cart interfaces are unchanged. See `docs/CREATIVE_ASSETS.md`.

## RC8 — retail storefront and operational workspace

Run `npm install && npm run setup` from a clean extraction with your existing `.env.local`. The commissioning command automatically applies migration 021 to a tracked installation. It stops on failed database, test, typecheck or build checks. Do not re-run the fresh installer on an existing database. No Prisma or Tailwind migration was made: the existing SQL transactions, Supabase clients and scoped CSS are retained to avoid breaking payment and stock consistency.

Public routes: `/`, `/shop?q=...&category=...`, `/cart`, `/product/[id]`, `/checkout`, `/account`, `/account/preferences`, `/track`, and `/info/{about,contact,faq,shipping,returns,privacy,terms}`. Customer preferences are stored by verified account ID and invalidated through private Realtime signals. Saved addresses can be selected at checkout; guests can still order. Newsletter consent is persisted, but promotional sending is not implemented. Policy copy must be supplied and approved by the business; unpublished pages explicitly say so. New arrivals are sorted by actual product creation timestamps. The editorial hero illustration is decorative, not a client product photograph. Actual product imagery must be uploaded by the administrator.

The administrator overview adds database-backed sales metrics and a 14-day confirmed order-value series, recent order actions, current stock and exceptions. Confirmed order value is not settled revenue. The integration check calls actual read-only provider endpoints; it does not prove payment capture, shipping, or delivery. `/admin/customers` shows a directory derived from the latest 500 matching order records, `/admin/inventory` shows stock and manual adjustments, and `/admin/pages` publishes approved legal and business content. These routes require administrator authentication; customer endpoints derive the user from the verified session.

Verified locally: 110 Node tests (behavioral and static checks), syntax transpilation across TypeScript source. Full installation, typecheck, Next.js build, PostgreSQL migration and live provider/browser journeys were not executed because the npm registry cannot be resolved in this environment and no configured staging database was available. Remaining gaps include variant inventory, coupon integration into transactional checkout, complete account recovery, WhatsApp, automated marketing sends, complete cancellations/credit notes/reverse logistics, bank settlement matching, full role/permission granularity, and production end-to-end tests. Do not claim the entire master prompt is completed. Rotate the previously disclosed Brevo key before setting your local environment.

## RC9 — product experience and live merchandising

Run `npm install && npm run setup` with the existing `.env.local`. Migration 022 adds SKU presentation fields without modifying stock, selling prices or historic orders. No new environment variables. In `/admin/catalogue`, open a product and configure its actual MRP (optional), subcategory, technical specifications (`Label: Value`, one per line), variant family key and option, approved direct HTTPS product video, and photos. Each variant is a separate existing SKU with its own price, stock and tax configuration; use the same family key to link variants. Only an approved real MRP above selling price displays an offer. Upload actual product photos directly from the catalogue panel. No product records are seeded automatically. Existing CSV import remains available for actual inventory; advanced presentation fields are managed in the admin form. Catalogue CSV export is authenticated and escaped for spreadsheets.

Product pages have a live delivery PIN check against enabled delivery zones, stock and configured tax policy; when live serviceability is required, approved package/courier rules and Shiprocket are checked. This is an estimate for one SKU/quantity, not a checkout quote or a promise of final serviceability. Buy now adds the selected item to the existing cart before entering checkout. Cart animation and the confirmation panel are activated only after server success. Payment, billing and inventory still use the existing authoritative SKU records and transactions. No business data is stored on the client.

For password recovery, add `${APP_ORIGIN}/auth/recovery` (expanded to the actual origin) to the Supabase Auth redirect allowlist, configure Supabase's recovery email/SMTP, and open the PKCE recovery email in the same browser that requested it. This flow uses Supabase Auth, not the Brevo order notification API. No real reset email was sent in testing.

Local checks: 118 Node tests (including static and pure logic checks), 114 TS/TSX syntax checks, 15 isolated Chromium layout checks at 320, 390, 768, 1024 and 1440 pixels. Full dependency installation failed because the Supabase SSR package was absent from the offline registry cache. Full compilation, React interaction execution, database migrations and provider operations are not verified. Remaining master prompt gaps: transactional coupons, WhatsApp, promotional and abandoned-cart sends, granular roles/permissions, automated bank settlement matching, mixed-cart shipping prices, complete cancellation/reverse-logistics and credit-note flows, XLSX exports, true server-side catalogue pagination, production security and end-to-end tests. No paid services or fabricated records added. Preserve and rotate secrets privately.

## RC10 — Integrated discounts, recovery, reports and reverse logistics

Run `npm install && npm run setup` (preserve `.env.local`). The existing terminal installer applies migrations 023–027 automatically. See `docs/RC10_INTEGRATIONS.md` for the new modules, external provider settings, tests and remaining limitations. No demonstration records or secrets are shipped. This release has not passed full compilation or live integration verification.
