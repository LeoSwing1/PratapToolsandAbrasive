# Client preview acceptance — 9 December 2026
Scope: continuation of Advanced Operations master. Target 12–13 Dec is a target, not a verified launch date. No remote DB or Vercel writes occurred. Previous 42 SQL files unchanged. Migration 043 is new and unexecuted.

| Requirement | Result / unresolved acceptance |
|---|---|
| 1 Project continuity | Existing project extracted; changes additive; no credentials or live DB changes. Full dependency-backed compile blocked. |
| 2 Brands | Existing 169 candidate identities and 197 source rows retained; Eastman (33), Turtle (13), Eibenstock (22) proposed from source groups and matching manufacturer model examples. Eight welding candidates remain unassigned; Stellar is confirmed as a brand, not as the maker of that sheet. INGCO retained separately. Owner must confirm each uncertain model and variant. |
| 3 Master catalogue | Filter tabs for all/pending/ready/approved/published/unpublished/duplicate review; brand/category/import/export links and 16-field presence checklist. Presence is not statutory or commercial approval. Existing linked product scope and 500-row supporting query bounds remain. |
| 4 Product entry/receiving | Owner catalogue creates new product; separate receipt workflows for owner and operations. Receipt records supplier/lot/date/count/HSN/GST; owner approves cost and adds to authoritative products.stock through original atomic adjustment RPC. Receipt journal is NOT FIFO allocation or remaining lot inventory. |
| 5 Pricing | Existing online price and cost workflow preserved; audited independent offline gross price with inclusive/exclusive conversion and MRP guard added. POS not yet connected. Actual batch COGS pending. |
| 6 Storefront | Existing white/blue/red theme, dual navigation, search, filters, animations retained; hero typography refined, comparison of up to three live products. Original profile imagery remains low-resolution; no new HD product imagery or recently-viewed feature. |
| 7 Creative media | Existing client imagery used. No Higgsfield job initiated; original verified HD photography and approved campaign assets pending. |
| 8 CMS | Existing campaign studio retained; no new verification of desktop/mobile assets and preview scheduling. |
| 9 Admin dashboard | Existing database-driven metrics and operational links retained; receiving/offline pricing shortcuts and selected overview metric links added. Full requested KPI redesign and date-range analytics pending. |
| 10 Roles | Owner and operations only; receiving checks actual role and inventory permission; owner-only costs. Database RLS and RPC grants source checked, actual role execution pending. |
| 11 Order lifecycle | Existing online worker and jobs retained; no verified end-to-end live transaction. FIFO/POS/NDR incomplete. |
| 12 Cashfree | Read-only sandbox verifier retained. Checkout, refunds and settlement integration incomplete. No switch from Razorpay. |
| 13 Shiprocket | Existing quotation, shipping, documents, tracking and reverse integration retained; no live verification. NDR, COD/freight report automation incomplete. |
| 14 GST | Existing GSTIN checkout and invoice engine retained. Statutory approval, live checkout, cross-state B2B policy and actual PDF generation in this environment pending. |
| 15 Printer | Prior registered station and invoice/label routing preserved; thermal protocols, actual device models and physical print test outstanding. |
| 16 Owner notifications | Existing Brevo jobs retained; full requested event coverage incomplete; no emails sent in this run. |
| 17 Hourly stock alerts | Per-SKU low and critical thresholds added. Zero stock takes precedence, default low=5 and critical=0 retains previous behaviour. Hourly unique report/recovery logic preserved. Actual scheduler and email testing pending. Legacy dashboard low-stock count still labelled <=5. |
| 18 Finance | Prior reconciliation retained; full real cost allocation and channel profitability pending. Offline price is not a sale. |
| 19 Realtime | Original stock mutation uses existing products signal triggers. No duplicate authoritative stock. Multi-device browser verification pending. |
| 20 Preview | Noindex, empty sitemap, commercial checkout/worker and payment/shipping/email adapter guards in private preview. Private source upload commissioning command; requires authorized separate staging project, private deployment access, all provider credentials absent/disabled and verified schema. No new deployed URL. |
| 21 QA | Node tests and source syntax plus isolated Chromium layout checks executed. No production build, SQL execution, live provider/physical print or authenticated browser testing in this environment. |
| 22 Delivery | One full master archive plus reports and isolated screenshots. Existing Vercel project found; old deployment not updated. No live URL for this update. |

## Source classification evidence
- Eastman: EPW-1690 and EMC110A are examples of matching manufacturer range; https://www.eastmanshop.com/collections/power-tools and https://www.eastmanhandtool.com/power-tools.html .
- Turtle: ST-241, ST-313S, ST-763S and ST-762S are matching examples; https://www.turtletools.in/product-category/high-pressure-washer/ and https://www.turtletools.in/shop/ .
- Eibenstock: EPDH 5 and EPP 180.1 are examples; https://ep-india.in/products/new-products-9 and https://ep-india.in/products/polishing-calendering/polisher-machine-83 .
- Neither the source welding sheet nor the reviewed external results uniquely identify Stellar. Keep unassigned. No manufacturer price/HSN/stock imported from the web.
- Mapping applies to review suggestions only, not existing database product brand IDs. Original `catalogue_key`, proposed SKU, source records and files are unchanged; no product publication.
