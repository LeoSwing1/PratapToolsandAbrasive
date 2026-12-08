# RC12 — Extended commerce automation

RC11 remains the base. Migrations 001–028 are unchanged; 029–033 extend it. No demo data, credentials, live provider calls or paid services are included. The single setup command remains `npm install && npm run setup` in Windows CMD (preserve `.env.local`). Run on staging first; installer applies missing migrations, runs preflight/tests/typecheck/build, and starts application/worker only after required gates pass. Never adopt migration numbers without verifying the existing schema.

## Customer WhatsApp

`/account/whatsapp` provides Supabase phone-change OTP verification and explicit opt-in/out. Requires approved Supabase SMS provider and phone-change settings. Set `CUSTOMER_WHATSAPP_ENABLED=true` and `CUSTOMER_WHATSAPP_TEMPLATE` only after approving a Meta utility template with two positional body variables (order ID and status); existing `WHATSAPP_GRAPH_VERSION`, `WHATSAPP_PHONE_NUMBER_ID`, `WHATSAPP_ACCESS_TOKEN`, `WHATSAPP_TEMPLATE_LANGUAGE` are shared. No owner consent setting substitutes for customer consent. Only verified account-owned orders with matching verified Indian mobile receive newly queued confirmed/shipped/out-for-delivery/delivered/RTO messages. Guest customers are not covered. Queue deduplication and opt-out are checked at send time; interrupted/uncertain sends require review. Provider acceptance does not establish delivery. No Meta or SMS send was executed here. Use `/admin/communications` to inspect message status.

## Mixed carts

`/admin/fulfillment/mixed` accepts real product UUID/quantity combinations, measured package dimensions and approved courier IDs/quote cap. The existing worker and optional checkout serviceability verification use an exact profile only. The order transaction rechecks composition and profile revision before inserting package and courier approval. Existing single-SKU rules still apply. No algorithm guesses parcel measurements, hazardous-material handling or packaging compatibility; arbitrary combinations and multiple parcels require manual measurements. Quoted freight is not the final provider charge and configured customer shipping charges remain unchanged.

## Aggregate settlements

`/admin/bank/allocations` permits an administrator to allocate one actual bank credit to two or more existing ledger entries of the same settlement type using a verified provider statement. Exact sum and date constraints, unique allocation, shared advisory lock and existing one-to-one matcher protections prevent double allocation. The worker finalizes approved batches. No new finance entries are created by matching. Review entries remain reserved; correct via a controlled accounting review, not a blind reallocation. Direct bank feeds, automatic provider settlement-detail ingestion, split/partial allocation and fee netting are not implemented.

## Credit notes

`/admin/credit-notes` and `/account/credit-notes`. The worker prepares drafts only for inspected full original product-line returns with a confirmed processed prepaid refund and original invoice snapshot. Tax amounts come from that snapshot, not current product pricing. Admin issuance requires a recorded tax-adviser approval and attestation of unregistered recipient, particulars, timing and authorization. Unique financial-year number and document snapshot; PDF endpoints verify admin or account ownership. A conservative November 30 date gate is included; earlier annual-return filing, applicable rules, particulars, recipient information, signing, and e-invoicing must be reviewed by the business. Not an automated GST filing tool. Partial line refunds, COD, B2B recipient GSTIN, fee credits, multilingual fonts and credit-note email dispatch are pending. No declaration of legal compliance is made.

## Worker

21 rotating lanes, including customer WhatsApp, settlement allocation and credit note drafts. Existing 9 AM IST owner report includes new notification and settlement reviews plus credit-note drafts. Existing billing, printing, Razorpay, Brevo, Shiprocket and refund workflows remain intact. `scripts/preflight.mjs` checks new table access.

## Verification

146 local Node tests passed (137 previous, 9 new; mixture of fixture-driven behavior and static source assertions). 140 TS/TSX files syntax-transpiled with zero diagnostics; not a semantic typecheck. `npm ping` failed EAI_AGAIN (DNS) and no local package cache is available. No successful dependency installation, full Next.js build, PostgreSQL migration execution, provider API calls, PDF rendering or hardware printing test. `tests/staging/extended_automation.sql` is a rollback-only script for a disposable staging DB; not executed here. Never run it against production. Use the same installer with approved credentials to exercise actual runtime gates. No external accounts were modified.
