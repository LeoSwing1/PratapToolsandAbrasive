# Master 25 — launch setup consistency

Based on Master 24. No new migration or dependency. All 53 migration files are byte-identical to Master 24. No environment files, database changes, provider calls or deployment actions were performed.

## Changes
- Commercial prepaid selection is now consistent across checkout, launch readiness, admin activation, and terminal activation. Selecting Cashfree (explicitly or by existing sandbox ID) blocks Razorpay prepaid activation even if legacy keys remain configured. Unsupported provider selections fail closed. COD remains subject to existing database approval rules.
- Launch page disables the incompatible prepaid checkbox and explains the blocked state. This does not disable a previously saved database flag; runtime checkout still refuses unavailable prepaid service.
- Fresh-install SQL now includes migration 053, which was absent in Master 24's aggregate script. Existing installations should use the incremental migration runner, never the fresh-install script.
- Preflight now checks the seven newer authentication, reference catalogue and provider-evidence tables and reports the selected commercial payment availability without printing credentials.

## Windows CMD
Extract into the existing root. Preserve .env.local, .git and dependencies. Back up database and verify the target before applying any missing migrations. If version 053 is already applied, no migration is required for Master 25.

```
cd /d C:\CURRENT-PROJECTS\pratap-ecom
npm run typecheck
npm test
npm run build
npm run preflight
npm run verify:pdf
npm audit
```

Run `npm run dev` in another terminal for browser testing. Use /admin/launch and /admin/integrations for diagnostics. Keep live Cashfree disabled until bank verification and commercial integration are complete. Do not run commerce:activate for testing. Review staged files for secrets and private catalogue material before committing to existing main branch. Do not push until local and staging checks pass.

## Actual tests
299/299 Node tests pass (three new tests). Two modified MJS scripts passed node --check. All 53 migration files unchanged. Typecheck and build were attempted but dependency modules are unavailable in this environment. No live database, mobile, provider or production checks were performed. Cashfree customer checkout, verified photos and commercial product data, Brevo and shipping live verification remain outstanding.
