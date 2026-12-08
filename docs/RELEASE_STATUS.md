# Master project — current status

Consolidated full source with all 36 migrations unchanged, compilation fixes, supplied branding and latest storefront. No new migrations or dependencies. Existing commissioned installations should use the root README startup command, not repeat setup. Historical notes below describe earlier development states, not current outstanding features.

Current limitations: latest full dependency-backed compile and end-to-end testing remain unverified in the authoring environment. Live payment, shipping, WhatsApp, physical printing and real order lifecycle require staging acceptance. Approved real stock, imagery, GST billing and delivery rules are required. Staff permissions are read-only departmental access; direct bank feeds, unmeasured packing, partial-value/COD credit notes, multilingual PDF fonts and promotional sends remain incomplete. Actual WhatsApp enquiries are customer-initiated links, not a persistent service-ticket module.

---

# RC13 update

See `RC13_AUTOMATION.md`. 152 local tests passed; dependency installation, actual PDF rendering, full compilation and live verification remain blocked.

# RC12 update

See `RC12_AUTOMATION.md`. 146 local tests passed; 140 TypeScript files syntax checked. Live database and provider tests and full compilation remain outstanding.

# RC11 update

See `RC11_AUTOMATION.md` for the current release scope and test status. Full compilation and live integration verification remain pending.

# RC4 — live synchronization and cleanup

Migration 018, account carts, revision-aware cart writes, catalogue/admin/private invalidation streams, automatic obsolete-route cleanup. 93 local tests passed (mixed source checks and fixture-driven tests), 86 TypeScript/TSX files syntax-transpiled. Offline dependency installation failed ENOTCACHED for @supabase/ssr. Full typecheck, production build, live migrations, realtime and external providers are not verified. See LIVE_SYNC_RC4.md.

# RC3 — terminal commissioning and runtime corrections

Adds checksummed transactional migration execution, explicit legacy adoption, administrator provisioning, approved atomic seed imports, production compile/start gate and migration 017 (billing-only approval no longer blocks automatic courier selection; activation requires a payment method). Existing integrations remain as described below. External provider tests, real database migration execution and browser/hardware verification are outstanding in the authoring environment. No live credentials or sample business data included.

# Current release: 1.0.0-rc.2

Real Next.js / Supabase application, not a demo. Latest changes: explicit service role grants, new Supabase API keys, fresh SQL installer (001–016), atomic approved checkout/automation activation, bulk delivery/GST mapping, actual action queues, order-specific operations, locking of package edits during shipment claim, and filtering completed approvals out of the worker. No live data is included.

| Capability | Status |
|---|---|
| Storefront, catalogue import, cart, checkout, customer account | Source implemented; live tests required |
| Customer tracking and invoice access | Source implemented; authorization core tests passed |
| Product/logo uploads | Source implemented; live Storage test required |
| Razorpay / COD | Adapter implemented; actual payment and webhook tests required |
| GST / PDF / print station | Source implemented; tax approval, PDF and hardware tests required |
| Shiprocket | Adapter implemented; live serviceability, shipment and AWB tests required |
| Brevo owner/customer alerts | Adapter implemented; sender and actual delivery verification required |
| Automation | Persistent execution and approved combined activation source implemented; worker and live DB tests required |
| Finance / returns / refunds | Partial; actual provider settlement/remittance imports and bank matching remain incomplete |
| Mixed-cart packaging, dynamic checkout freight, reverse logistics, credit notes, granular RBAC, marketing | Pending |

77 Node tests passed (mixed static and fixture-driven tests). 85 TypeScript/TSX files transpiled without syntax diagnostics. npm offline install failed ENOTCACHED for @supabase/ssr. Full dependency installation, full typecheck, production build, browser test, migration execution and live provider transactions have not been verified. Do not launch before staging acceptance. See LAUNCH.md.
