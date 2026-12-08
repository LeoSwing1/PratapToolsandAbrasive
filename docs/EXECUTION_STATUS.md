# v0.6.0 execution audit

| Workflow | Change | Verification |
|---|---|---|
| Billing | Configurable approved GST-inclusive fee rates/SAC; immutable fee snapshot at order creation; invoice reconciles line totals; sequential counter conflict fixed | Invoice line output tested; SQL not executed |
| Owner mail | Existing event queue plus optional real PDF attachment | Source implemented; Resend not connected |
| Customer mail | New invoice issuance trigger, queued PDF email | Source implemented; Resend not connected |
| Print | Authenticated station API, atomic claim, durable Windows journal, provider PDF retrieval, print utility invocation, acknowledgement replay, review and audited release | Nine new behavior tests include six station cases and print process error / two invoice cases; real hardware not tested |
| Checkout | Same request/cart-revision replay, immutable identity hash, atomic reservation and COD cart cleanup, single gateway setup claim, captured prepaid cleanup only for purchased revision | Source and static guards; staging SQL test supplied but not executed |
| Scheduler | Node worker repeatedly calls existing authenticated endpoint | Source implemented; not started against a live app |
| Admin | Tax policy approval, controlled checkout activation, print exception release | Source implemented; browser not tested |
| Shiprocket | Existing adapter retained; per-order approval and actual package needed | Live calls unverified; dynamic checkout rates, pickup, normalized tracking still pending |
| Other | Finance reconciliation, returns/refunds/RTO, full RBAC, marketing, full responsive browser audit | Pending |

Actual verification: npm install failed DNS EAI_AGAIN; npm test 39/39; global TypeScript syntax transpilation 58 files 0 errors. No production build, live API or SQL migration execution. The source is not release-certified.

See README for commissioning and configuration. The previous version's historical status documents are not authoritative for new functionality.
