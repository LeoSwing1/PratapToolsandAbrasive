# Testing and production readiness
Executed in the development container: 252 Node tests (including six new marketplace tests), 208 TypeScript files syntax-transpiled, strict standalone marketplace-core typecheck. 18 isolated Chromium checks (9 widths × populated fixture and empty catalogue) reported no document horizontal overflow or broken loaded images. The isolated renderer transpiles JSX and uses mocked hooks/Next Link/Image components; it does not hydrate the application or contact Supabase. The synthetic fixture is not packaged as production data. Reference comparison is informational because artwork, logo, dates, data and ticker differ; pixel-perfect acceptance not claimed.

Actual dependency install `npm install --offline --ignore-scripts --no-audit --no-fund` failed ENOTCACHED for @supabase/ssr; no actual Next production build, full typecheck, live SQL execution, PDF rendering, authenticated browser tests, checkout or provider/hardware tests executed here. No CWV or FPS measurements, no deployment performed.

Windows CMD local verification (preserve .env.local, certificate and private merchant configuration):
1. Back up database; apply 047 on disposable staging and run rollback-only `npm run verify:staging -- --confirm-disposable-staging` with staging environment configured. All previous 46 SQL files unchanged.
2. `npm run db:migrate` (after staging passes; applies missing migrations only).
3. `npm run typecheck && npm test && npm run verify:pdf && npm run build`
4. `npm run local:start`
5. Optional genuine browser screenshots: `npm install --no-save --package-lock=false playwright` then `npx playwright install chromium` then `npm run verify:visual`. Output visual-results/ is ignored by Git. The script checks the actual running page at nine widths, captures screenshots and creates a 1024 px difference image; no test purchases. Run only against an authorized preview or local app. Use an approved staging catalogue if testing populated shelves. No actual orders or test records are inserted into production.
6. Owner: `/admin/marketplace` → set motion and optional sections; existing `/admin/campaigns` for scheduled banners, `/admin/taxonomy` for categories and brands, `/admin/catalogue/handover` for approvals.
7. Deployment: keep existing private-preview safeguards and Vercel deployment protection. Validate schema/build/authentication with staging env; configure Vercel credentials privately; deploy preview only after passing tests. Do not upload private catalogue or merchant files to public assets. No live URL is claimed.
