# Windows update and protected Vercel preview

Preserve the existing .env.local, SSL files, private merchant configuration, database and administrator. Do not reseed or run full setup. Extract the cumulative ZIP at C:\CURRENT-PROJECTS\pratap-ecom. Only migration 048 is new; the earlier migration checksums remain unchanged.

```cmd
cd /d C:\CURRENT-PROJECTS\pratap-ecom
npm run db:migrate
npm run typecheck && npm test && npm run verify:pdf && npm run build
npm run local:start
```

Back up the database first and preferably execute the new migration and verify the SQL functions on staging. The existing migration runner checks prior applied migrations. If dependencies are actually missing on Windows, install using the existing package.json rather than changing credentials. Verify `/admin/marketplace` (save draft, publish, restore), `/admin/combos` (owner-reviewed products only), `/combos` and `/track-order` on the running app. For real browser visual regression, use the existing `verify:visual` script as documented in the README. The screenshots included in this release report were isolated fixture renders, not actual running-app captures.

## Protected deployment, not automatic production activation
1. Confirm domain registration with client; do not purchase automatically. Register `newprataptools.com` and add apex and `www` to Vercel only after authorization.
2. Use a protected Preview deployment of the existing Next.js project. Copy the names/values of environment variables privately from the existing deployment settings, never upload local .env files or private catalogue/merchant files. Use staging database/provider credentials for sandbox verification; preserve live database. Set actual `APP_ORIGIN` for each environment. Keep previews protected/noindex and payments, shipping and workers gated. Do not mix test and live provider keys.
3. Use the exact DNS records Vercel displays for this project. Verify ownership, automatic TLS, apex canonical redirect and `www` redirect to apex. Do not guess record values. Domain and HTTPS must be verified before public launch.
4. Set the production origin to `https://newprataptools.com` only on the approved production environment. Confirm Supabase Auth Site URL and permitted redirect URLs using actual callback routes in the application. Verify sign-in, email and password recovery. Configure each provider's exact supported callback/webhook URL only after endpoint implementation and approval. Do not register a nonexistent Cashfree production webhook.
5. Configure Brevo sender-domain verification using the provider-generated DNS records. Verify delivery (not only acceptance). Confirm applicable Shiprocket webhook settings and allowed origins. Keep Cashfree production credentials disabled until its full checkout/settlement flow is implemented and tested.
6. Verify product publication, stock, COD eligibility, GST, invoice PDF, genuine AWB and print queue, actual tracking, refunds, settlement and role access on staging. Perform authorized live commissioning separately. Confirm the printer model and run a 4×6-inch physical label test before printing live shipments.
7. Only after approval, remove preview noindex protection for public storefront, check canonical URLs, sitemap/robots, submit Search Console and validate Merchant Center product data and policies.

Expected routes: `/`, `/admin`, `/track-order` (redirects to `/track`). No DNS, account activation or Vercel deployment was performed by this release.
