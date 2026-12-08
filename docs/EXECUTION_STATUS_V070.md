# v0.7.0 — operational development register

| Function | Execution status |
|---|---|
| Finance | Database-backed evidence ledger, administrator mutation, recent CSV and captured-payment reconciliation added |
| COD | Verified manual collections/remittances/refunds recorded separately from order payment status |
| Returns | Authenticated customer item-level requests, quantity cap, approval and physical inspection/restock transaction |
| Refunds | Approved prepaid refund worker uses stable Razorpay idempotency key; provider response identity verification; pending polling and read-only review recovery |
| Tracking | Shiprocket AWB-matched tracking normalization, persistent status history, owner and customer email jobs |
| Dispatch | Physical packing confirmation, provider pickup and manifest jobs; automatic execution opt-in |
| Automation | Persistent rotating work lanes and bounded existing worker |
| Existing v0.6 | Retained billing/printing/checkout/notification/demo features |

## Provider references used
- Razorpay normal refunds and idempotency: https://hdfcbank-collectnow-docs.razorpay.com/api/refunds/normal-refunds-idempotent/
- Razorpay refund read: https://hdfcbank-collectnow-docs.razorpay.com/api/refunds/fetch-specific-refund-payment/
- Shiprocket tracking: https://apidocs.shiprocket.in/ (status codes and AWB tracking)
- Shiprocket public Postman workspace pickup and manifest documentation: https://www.postman.com/shiprocketdev/shiprocket-dev-s-public-workspace/collection/qu05zax/shiprocket-api

## Verification
49 Node tests passed (30 static + 19 behavioral, including ten new); 66 TypeScript/TSX syntax transpilations passed. No full typecheck, SQL execution, production build, browser testing, real payments, pickup, email or printer verification. npm registry DNS failed. No live services enabled. Apply migrations 010–012 in staging, then execute both rollback-only lifecycle scripts and run full acceptance testing. Financial allocations are manually reconciled, not automatically imported. Approved product return policy, taxation and provider configuration remain client dependencies. See README for setup and remaining gaps.
