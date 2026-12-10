# Advanced phase acceptance audit — 25 sections

Status describes source implementation, not live certification. Existing master: 41 migrations, 204 offline tests; no batch lots or Cashfree/POS in the source at baseline. Current update: additive 042, new registered printing and hourly stock reports, courier strategies, integer-paise pricing preview and read-only Cashfree sandbox verifier.

| Section | Status and evidence | Remaining acceptance criteria |
|---|---|---|
| 1 Existing audit | Implemented: inspected master, preserved original source and migrations. | Live environment verification. |
| 2 Order state machine | Already implemented for online prepaid/COD, durable jobs, payment review, reservation, invoice, packing, genuine shipping refs, pickup, dispatch, returns and refunds. | POS, FIFO, fuller NDR/RTO workflows and live lifecycle. |
| 3 GST billing | Already implemented: seller approvals, historical HSN, product/fee tax snapshots, GST recipient, PDFs, credit notes, email and print. | FIFO-linked costs, offline invoice, wider credit-note/refund/correction support, statutory review including e-invoice/e-way bill applicability. |
| 4 Billing & Print Centre | Enhanced: registered devices, OS invoice/label routes, health, 100 recent queue rows and authorized reprints. | Full document previews, backup routing, physical test and other document types. |
| 5 Hardware | Awaiting hardware. Configurable OS printer names, manufacturer/model/connection metadata. | Driver and paper settings manual; raw protocols, profiles for DPI/margins/copies and actual hardware test pending. |
| 6 Windows agent | Enhanced: private token, fixed Get-Printer discovery, heartbeat and route check. Existing journal handles ambiguous submissions. | Windows commissioning, optional task scheduler, physical confirmation. |
| 7 Print queue | Enhanced: existing claimed lease, submitted/review, owner reprints with audit. | Additional explicit states, backup routing, automated manifest/slip/receipt jobs. |
| 8 Shiprocket | Existing auth/serviceability, create/AWB/label/pickup/manifest/tracking/reverse. Official serviceability docs consulted. | Token cache, webhook/NDR/cancellation/weight/COD report contracts and account capability verification. |
| 9 Courier rules | Enhanced cheapest/fastest/balanced, allowlist, COD, quote cap, blocked courier filtering, exact measured profile. | Performance scoring, product restrictions, volumetric policy validation, live provider. |
| 10 Documents | Existing invoice/label automatic queue, provider manifest retrieval and human readiness. | Packing-slip and manifest print routing, physical verification. |
| 11 Cashfree | Partial: separate sandbox GET verifier and raw-byte signature helper; mocked tests only. | Create order/session, hosted checkout, durable provider identity, webhook endpoint/idempotency, refunds, settlements/disputes; owner approval before switching. Razorpay untouched. |
| 12 Pricing | Existing confidential cost/expense fields and audited online price changes. | Independent persistent offline price, purchase GST, effective date history and actual batch cost. |
| 13 Live pricing | Enhanced: integer-paise inclusive/exclusive preview, recoverable GST assumption, offline/online profit, MRP check, uplift and contribution estimates. | Product-editor integration and offline price persistence; statutory pricing approval. |
| 14 Shipping charges | Existing separate checkout fee fields and billing snapshots; preview estimates expenses separately. | Full channel-specific ledger/analytics and verified freight expense matching. |
| 15 POS | Missing; awaiting scope approval and unified FIFO design. | Same authoritative inventory, real payment recording, retail invoice/receipts/returns. No fake POS. |
| 16 Inventory | Existing single product stock, atomic reservations, manual adjustments, realtime. | FIFO lots, batch receiving, audited historical costs and reconciliation; no duplicate stock ledger added. |
| 17 COGS | Missing actual batch COGS. Preview is an estimate only. | Allocated lot costs and historical channel profitability including refunds/RTO. |
| 18 Analytics | Existing online sales dashboard, actual delivered rankings and finance summaries. | Offline/combined, batch, historical COGS, comprehensive date range/expense analytics. |
| 19 Finance | Existing gateway/payment reconciliation, COD records, bank imports and settlement allocation. | Cashfree ledger, offline methods, detailed provider fees/taxes/disputes and direct feeds. |
| 20 Owner email | Enhanced opt-in hourly active-stock/HSN-format digest, one per IST hour with bounded retries and all-clear on next eligible cycle. Existing daily report and order alerts retained. | Immediate inventory critical events, HSN formal approval, per-item recovery, new-product/price/receiving events, weekly/monthly schedules, actual limits and delivery. |
| 21 UI | Existing approved white/blue/red storefront preserved. Added print centre and live calculator using existing admin styles. | Separate admin splash, broader UX redesign, approved media and responsive/browser checks of new pages. |
| 22 Roles | Existing Owner + one Operations account; new financial and device actions owner-only. | Live role verification, approved POS permissions. |
| 23 Protection | 41 original migration files unchanged; 042 additive; env credentials absent; original private catalogue preserved. | Run only missing migrations locally; review backup. |
| 24 Testing | Offline behavioral, mocked provider and source tests, syntax checks and prepared rollback-only staging script. | Dependency-backed typecheck/build, SQL execution, browser, live APIs, physical printer. |
| 25 Delivery | Complete master ZIP, requirements copy, audit, guides, test report, readiness checklist. | Client decisions and commissioning. |
