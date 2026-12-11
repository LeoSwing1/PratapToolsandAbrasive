# Mobile overhaul — verification and limitations

## Changes
- Dedicated mobile header and five labelled icon navigation destinations; transparent derivatives of the existing logo assets. Custom tap feedback and visible keyboard focus, no reliance on browser tap blocks.
- Native modal search, real catalogue suggestions, session-only recent searches; mobile filter sheet uses the existing filter state. Cart drawer and standalone cart share the same revision-protected API.
- Rounded, image-led mobile hero, category and product components, accessible purchase controls, bottom navigation safe-area clearance; existing animation and business logic preserved.
- Sanitized catalogue error classification on homepage, catalogue, brand/category and cart routes. Genuine empty catalogue stays empty. No test products inserted.
- Shared public mobile navigation and styling on account, contact/policies, tracking and checkout; checkout intentionally hides bottom navigation. Admin navigation and permissions are preserved, not comprehensively redesigned.

## Executed verification
- `npm test`: 273 passed, including three new source/helper tests. These are not end-to-end interaction tests.
- TypeScript transpilation syntax diagnostics: 221 source files, zero syntax errors. Full dependency-backed typechecking is NOT equivalent.
- Isolated Chromium source markup render (mock hooks and Next components): 20 after-layout checks, empty and populated synthetic fixtures at 320, 360, 375, 390, 412, 430, 768, 1024, 1440 and 1920px. Zero document overflow and broken loaded images. Mobile header targets >=44px; bottom navigation targets >=56px. Native search dialog opened through browser DOM for screenshot only. React hydration, click handlers, backend requests and actual rendering of every route are not verified by this isolated harness.
- Before screenshot is a source-based baseline using the prior master, not a screenshot of production. Synthetic fixtures never entered production or the deliverable database. No live network access: deployed hostname fails DNS in this environment; web retrieval also failed.
- `npm run typecheck`: unavailable Next/React/Supabase type dependencies. `npm run verify:pdf`: missing pdf-lib. `npm run build`: missing Next. Existing user's master.16 compiled successfully locally, but new master.17 is not yet dependency-backed verified. Do not claim release is production-ready.

## Actual application acceptance (Windows CMD)
1. Extract into the project root, keeping existing `.env.local`, SSL certificate and private merchant configuration. All 49 SQL migrations unchanged. If 048 or 049 were never applied, run the usual migration command once; otherwise no migration or repeated setup.
2. `npm run typecheck && npm test && npm run verify:pdf && npm run build`
3. `npm run local:start -- --production`
4. In another terminal (optional Playwright installation if absent): `npm install --no-save --package-lock=false playwright` then `npx playwright install chromium`, then `npm run verify:mobile`.
5. The command exercises real search/menu/cart opening and closing and filter modal where products exist, captures screenshots of homepage and public/account/checkout/login routes, and records failures. Run against a protected staging deployment by setting `PT_VISUAL_URL` to its authorized URL. For before/after actual screenshots, run the script on both versions or use the existing visual regression command on the old build. Product-specific routes, authenticated admin, interactions involving real cart changes and checkout must be tested using an authorized staging account and approved inventory. Do not perform live payment or shipment bookings.

## Remaining limitations
- Real device touch, actual full browser interaction testing, accessibility audit and performance metrics pending. No measured Core Web Vitals or production deployment.
- Full visual audit of every authenticated admin route, wishlist actions, gallery transitions, advanced animations and full end-to-end commerce remain pending. ConfirmDialog is available but not wired to a destructive flow; no claims about its runtime behavior. Existing checkout and provider operations untouched.
- Some manufacturer artwork and original SKU-specific photographs remain unavailable. Current actual catalogue status cannot be inferred from the isolated screenshots.
