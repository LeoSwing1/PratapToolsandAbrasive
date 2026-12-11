# Pratap Tools & Abrasives — Master 18 authentication upgrade

**Status: development handoff; not production-certified.** Base archive: Master 17 mobile overhaul. This is the cumulative project archive, not a patch. No live database, user, payment, shipment or deployment was touched. The existing `.env.local` is not included. Earlier SQL migrations are byte-for-byte unchanged.

## Implemented in source

- Owner sign-in uses verified Supabase identity and the existing `admins` grant, with a safe provider-code diagnostic, an authenticated redirect, and a read-only owner verification command. The actual production login failure cannot be reproduced here and is not claimed resolved.
- Authentication pages suppress the admin sidebar through `AuthShell`. Existing public URLs and protected page checks remain. This is pathname-based shell separation, not a physical route-group refactor.
- Owner, staff and customer recovery forms use a service-only, database-backed per-email two-minute cooldown and Supabase-generated recovery tokens. Link confirmation is an explicit server action, followed by the corresponding reset form. No passwords or raw recovery tokens are stored in new tables.
- New employee invitations create a Supabase invite identity, stage a disabled Operations assignment, email the activation link using the existing provider, and only enable operations access after the verified invitee chooses a password. The original one-active-operations-account policy is preserved. Invitation history and provider acceptance are displayed. Secure recovery links are preferred to temporary passwords. Existing authorized manual reset/assignment mechanisms remain for recovery.
- Customer registration collects name, email, mobile, confirmed password and terms acceptance. Registration uses Supabase's configured confirmation-email transport; configure Brevo SMTP there for branded registration verification. Recovery and invitation use the existing transactional API. There is no duplicate email send for a single recovery event.
- Customer account retains existing order, shipment, saved-address, wishlist, credit-note, return and notification features; adds invoice links and explicit same-browser guest-order/cart linking. Only verified email + server-side guest-cart cookie can associate an unlinked historical order. Merge is idempotent per guest-cart ID, uses the maximum quantity per SKU, and rejects stale/insufficient inventory. Checkout recalculates prices. Other-device historical orders require a separate verified ownership process, not implemented.
- The account, preference, cart and checkout identity checks distinguish internal identities from customers; existing guest checkout stays available. Existing order access checks continue to require an owner ID or matching guest-cart capability.
- Auth email template produces escaped HTML and plaintext; existing Brevo provider maps HTML to `htmlContent`. Provider acceptance ID, recovery, invitation and password-change events are recorded in service-only tables. Accepted is not delivered; ambiguous sends are marked review, never automatically replayed.
- Owner-only `/admin/security` shows the latest 100 auth events. `/admin/notifications` links to existing communications register; `/admin/employees` links to the upgraded employee manager.
- Existing commerce, catalogue, private catalogue assets, GST, dispatch, printing, finance, worker and integration code is carried forward. There is no new activation of live payment or shipment providers. Existing source includes Razorpay checkout and Cashfree sandbox verification; do not interpret the archive as newly enabling live Cashfree checkout.

## Database migration

`supabase/migrations/050_auth_recovery.sql` adds `auth_recovery_limits`, `auth_security_events`, `employee_invitations`, `guest_cart_merges` and service-role-only RPCs. It adds a pending-invitation guard to the existing `configure_department` function without removing previous migrations, users or records. It adds a conservative guest cart/order association function. All new private tables have RLS and explicit privilege revocations. The existing migration runner has a marker for version 050. SQL was source-inspected but not executed against PostgreSQL or Supabase here.

## Routes

- `/admin/login`, `/admin/forgot-password`, `/admin/reset-password`, `/admin/security`, `/admin/employees`, `/admin/notifications`
- `/staff`, `/staff/login` (alias), `/staff/forgot-password`, `/staff/reset-password`, `/staff/activate`
- `/account`, `/account/login` (alias), `/account/register`, `/account/forgot-password`, `/account/reset-password`
- `/account/recovery`, `/account/reset` (legacy redirects); `/auth/recovery` (legacy callback), `/auth/confirm` (new recovery confirmation), `/auth/verify` (registration PKCE callback).

## New commands

`npm run admin:verify -- owner@example.com` — read-only verification of the configured Supabase project, verified identity and owner grant. Does not test a password or change the grant.

`npm run verify:auth` — six source-level/unit checks. Not a live auth end-to-end test.

Existing commands `npm run db:migrate`, `npm run admin:grant`, `npm run email:test`, `npm run test:workflow`, `npm run test:printing` remain.

## Installation (Windows CMD)

1. Back up the entire existing directory, its `.env.local`, and the database. Use a staging clone with test accounts first. Do not extract over a running production process.
2. Extract this archive directly into `C:\CURRENT-PROJECTS\pratap-ecom`, replacing the project files. Do not delete the existing `.env.local`. Keep private catalogue and merchant source files out of Git and deployment.
3. In CMD:

```cmd
cd /d C:\CURRENT-PROJECTS\pratap-ecom
npm install
npm run test
npm run verify:auth
npm run typecheck
npm run build
npm run admin:verify -- prataptoolsabrasive@gmail.com
```

4. After the build and review pass, apply migrations to the staging database first with `npm run db:migrate`. It uses the existing ledger and only applies missing migrations. If the database is untracked, stop and verify the exact last applied version before adopting; never guess `--adopt-through`. Do not run seeding or full commissioning for this upgrade. Back up production again and apply the same migration only after staging approval.
5. Verify the environment configuration below. Run `npm run dev` and perform the manual acceptance checks. Only then commit/deploy the reviewed changes through the existing Vercel workflow. Do not commit `.env.local` or any private source data.

## Supabase and Vercel configuration

- Existing Supabase URL, public key and server key must reference the same project in both local and production settings. Do not replace credentials just to install this upgrade.
- Existing `APP_ORIGIN` must be the exact HTTPS production origin (and `http://localhost:3000` for local testing). Keep the existing `EMAIL_PROVIDER=brevo`, verified `NOTIFICATION_FROM`, and `BREVO_API_KEY` configuration. The mail adapter intentionally blocks sending from Vercel preview/private preview.
- Supabase Auth: enable email confirmation and password authentication; set the approved Site URL; allow the exact local and deployed `/auth/verify` and existing `/auth/recovery` callback URLs. Confirm the expected PKCE callback behavior and link expiry. Configure custom SMTP through Brevo for signup verification (no additional API send for signup). Disable click tracking on authentication messages where possible and prevent request logs from retaining secret-bearing link query strings.
- Do not enable owner MFA before verified enrollment and recovery testing. The package does not configure MFA.
- No Vercel production deployment, live credentials check, email delivery, account change or SQL execution was performed in this environment.

## Test evidence

Node 22.16.0: `npm test` 279/279 passed; `npm run verify:auth` 6/6 passed; `npm run test:workflow` 25/25 passed; `npm run test:printing` 18/18 passed. The workflow/printing subsets are included in the full run and do not prove physical printing. Syntax-only TypeScript transpilation: 241 files, zero diagnostics. Existing static regression tests were updated only to reflect migration 050 and the new recovery implementation. Test logs are included.

Blocked: `npm install --offline` failed with ENOTCACHED for @supabase/ssr; an ordinary install attempt also did not complete. `npm run build` failed (`next` missing); typecheck failed because dependencies/type declarations are missing, so semantic type correctness is unverified. PDF verification failed because `pdf-lib` is missing. Mobile and visual verification failed because Playwright is missing. Actual PostgreSQL migration, RLS behavior, invite token semantics, browser/mobile and Vercel runtime, email delivery, password resets and session revocation were not verified.

## Required acceptance before production

- Use non-production test identities; confirm owner login with the current account and read-only grant verification. Test invalid passwords, expired sessions, missing grants, logout and cookie persistence.
- Confirm signup and email verification from the intended browser; test wrong-role sign-in, unauthorized APIs, recovery expiration/replay, password change, and refresh-session revocation. Supabase access tokens may remain valid until expiry; verify authorization on every protected action.
- Validate invitation staging/activation on the actual Supabase version, including `invited_at`, link expiry, provider acceptance, failed stage/failed email recovery, pending account access denial, suspension/reactivation, and operation slot concurrency. For a partially created identity, review the existing Auth account and invite record; do not repeatedly create identities. A full resend/cancel/reconciliation UI is not included.
- Check existing guest checkout, account cart merging, matching-email-and-cart order ownership, invoices, RLS, stock validation and different-user isolation. The merge preserves original guest-cart records and is one-time per cart ID.
- Confirm Brevo sender, SMTP verification emails, secure link configuration, actual delivered/bounced statuses and password-change confirmation. Do not retry an ambiguous provider response without reconciliation.
- Run full build, PDF, mobile/visual and live staging regression tests before production. Test 320–1920px, real print devices separately, payment/logistics sandbox only.

## Remaining scope / deliberate limitations

This is a substantive but partial Master 18 implementation, not all 25 specification sections completed. Not implemented or fully verified: physical route-group separation; comprehensive login telemetry and login/IP throttling; complete employee profiles, invitation resend/cancel UI and automated session revocation on suspension; temporary-password credential expiry and force-change (secure link preferred); MFA; dedicated account subpages for every requested customer module; cross-device guest order linking and wishlist merge; customer verification resend UI; durable auth email retry queue, signed Brevo delivery webhook/bounce handling and full email event matrix; password visibility/strength and full UI overhaul; additional interactive CLI account-mutation commands; production root-cause proof and actual end-to-end test matrix. Existing commerce notification workers remain, not replaced by invented events. No claim of production readiness.

See `FILE_CHANGES.txt` for the exact source/archive change inventory.
