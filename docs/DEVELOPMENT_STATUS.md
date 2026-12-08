# Phase 02 — transaction foundation (not production ready)
Source implemented: category/search/sort, product detail routes, provisional wordmark splash, database guest cart, checkout quote and address validation, explicit approved pincode table, atomic inventory deductions, Razorpay order creation and signature/capture checks, webhook deduplication, COD confirmation, document records, print-ready confirmation/packing/address pages, protected five-second order polling.

Decisions: retain Next.js/Supabase SQL RPC architecture; no destructive migration. GST product prices inclusive; gst_bps is basis points (1800 = 18%). Product GST only; shipping/COD fee tax policy and legal invoice require review. Stock is available stock; pending prepaid orders deduct availability as reservation, without separate reserved counter. No automatic release until verified gateway state; operator recovery is required. Pincode table is manual approved serviceability, not live Shiprocket. No fake AWB. Documents are not tax invoices. Browser printing does not confirm physical print. No actual email or shipment execution. Payment adapter is Razorpay only; Cashfree pending.

Known gaps: no verified deployment, dependency build or DB integration tests; no persistent checkout idempotency token across reloads, recovery of ambiguous gateway creation, automated expiry/reconciliation, cart ownership linkage to order, prepaid cart cleanup, concurrent-tab cart merge, rate limiting, full address verification, guest order tracking, variants/images, true Realtime, role granularity, invoice numbering/GST split, PDF generation server-side, Shiprocket, notification worker, finance, refunds, security hardening. Keep commerce disabled until launch gates are met. Test mode is not proof of live readiness.

## Phase 03 (0.3.0)
Added shipment/package records, serviceability and manual Shiprocket shipment/AWB/label/tracking adapter, locked job claims, restricted sequential invoice snapshots/PDF, invoice batch printing, print queue, admin realtime invalidation with polling, expired-payment reconciliation and Resend confirmation jobs. External integrations unverified; no automatic physical printing, shipment creation, dispatch email or safe automatic stock release. Fee GST and full financial reconciliation pending. No client scope or subscription changes authorized.

## 0.3.1 storefront refresh
Source implemented: responsive storefront, category tiles, filters, product detail quantity selector, persistent cart drawer, mobile navigation, checkout presentation. No changes to server APIs or migrations. Approved imagery, browser validation and production build pending.

### v0.3.2
Added storefront content administration, URL galleries, image zoom, search overlay, cart animation, loading skeletons, customer accounts and scoped order history, configurable footer, partial Hindi UI, and client pagination. See README for remaining limitations. No production verification performed.

## v0.3.3
Refined public UI; WebGL decorative aurora; corrected promotional overlay; missing Supabase configuration handled gracefully in account/product routes; admin authorization fails closed. 17 static checks passed; 37 TS/TSX files syntax-transpiled. Dependency install blocked by uncached @supabase/ssr. No browser, full type-check, build, GPU shader or live auth validation. No migration or new dependency. Payment and shipping code preserved.

## v0.4.0
Added isolated dev-only storefront/admin demos, 12 sample products, 11 original SVG illustrations, labelled sample reviews, compact responsive admin navigation, product editing, audited atomic stock adjustments, recent order filters, paid-purchase review submission/moderation, delivery zone configuration, billing drafts, financial order-value summary, integration register. Live verification pending. Existing phase 01–03 adapters remain; no external credentials or subscriptions were provisioned.
