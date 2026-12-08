# Phase 03 — Operations (implementation preview)
Apply migration 003 only after 001 and 002 on a staging Supabase project. Back up first. No migration has been executed here. Realtime uses a PII-free signal table with admin-only RLS; retain polling fallback. Configure retention for signal records before production.

## Shipping
Set SHIPROCKET_ENABLED=true only after credentials and account approval. Set pickup location to the exact registered pickup name and its pincode. In /admin/operations select a confirmed order, save actual packed kg and cm, check serviceability, inspect returned courier options, create shipment, assign an eligible courier ID, generate label, then refresh tracking. Verify provider checkout amount including fees in staging before live use; the Phase 02 checkout still uses approved local delivery zones, not live provider rates. No automatic booking or pickup. Job claims prevent repeated calls; a running or review job requires operator investigation in the provider dashboard, not blind retry. No recovery UI yet. Tracking response is stored raw; no status normalization or customer tracking UI. Provider label format is provider-controlled; select 4x6 in provider settings if available. Labels are opened individually, not automatically printed. Never treat print preview as physical confirmation.

API sources: https://apidocs.shiprocket.in/ and https://support.shiprocket.in/support/solutions/articles/43000337456-shiprocket-api-document-helpsheet .

## Billing
Restricted invoice implementation, not compliance-certified. Requires approved billing_settings seller name/address/GSTIN/state code/prefix and HSN on products before orders are placed. Destination code must be verified manually against delivery location. Only zero shipping/COD fees supported; other orders retain confirmation documents until tax treatment is implemented. Existing order items without historical HSN/GST snapshots are blocked. Issue at the legally appropriate time after accountant review. No B2B GSTIN, credit note, e-invoice, fee tax or fiscal rounding review yet. PDF uses Helvetica and replaces non-ASCII characters; multilingual font support required before live use. A4 PDF and browser batch invoices supported. No physical printer agent or label batch print.

## Payments and jobs
Call GET /api/operations/run with Authorization: Bearer <CRON_SECRET> using an approved scheduler (no schedule automatically installed). It checks three expired pending orders and one email job per invocation. It never automatically releases stock because late payment remains possible. Manual review remains necessary for absent gateway order ID or uncertain captures. Existing unique request_id rejects duplicate checkout requests; full replayable checkout idempotency is still pending. No payout settlement sync. Running jobs abandoned after interruption require provider inspection. Cron scans oldest pending orders; persistent pagination/fairness and automated recovery remain pending.

## Notifications
Resend confirmation sender is disabled by default. Verified sender required. Persistent job claim and provider idempotency key; bounded retry for 429, uncertain results held for manual review. Accepted does not mean delivered. Dispatch email and delivery webhooks pending. No live sends in this environment.

## Verification
Run npm install, npm test, npm run typecheck, npm run build. Test in staging before enabling checkout, Shiprocket, invoices or email. See DEVELOPMENT_STATUS.md. No real customer data or credentials included.
