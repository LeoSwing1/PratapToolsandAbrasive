# RC10 — Transactional promotions and operations

## Single commissioning command

Preserve the existing `.env.local` and run `npm install && npm run setup` from the project root in Windows CMD. The terminal installs additive migrations 023–027, verifies required database tables, runs the tests, and requires full typechecking and production build to pass before startup. Existing tracked migrations 001–022 are unchanged. An existing untracked manual database installation may be adopted only with the correct verified `--adopt-through=N` value. Do not run the fresh installer over an existing database.

## New operations

| Module | Actual workflow | Boundaries |
|---|---|---|
| Coupons | `/admin/coupons`: create percentage coupon, start/end in IST, minimum amount, optional global usage limit, enable/pause. Customer enters code at checkout. Pricing validated again in locked SQL transaction; pending orders reserve a use. Invoice line prices and refund ceilings use discounted prices. | No fixed-amount or per-customer coupons. Coupon tax treatment requires accountant approval. |
| Bank reconciliation | `/admin/bank`: import normalized CSV with bank alias, reference, booking date, credit/debit and INR amount. Automatic exact 1:1 match against recorded ledger movements. Worker rotates outstanding entries. | Does not pull bank statements or allocate aggregate settlements automatically. No guessed matches or new ledger entries. |
| Excel | Catalogue, orders, finance: genuine .xlsx exports, up to 10,000 rows. Numeric amounts in paise as labelled, text never formulas. | Larger reports require an extended export workflow. |
| Employees | `/admin/staff`: grant/revoke inventory, order-summary and finance-summary read permissions to existing verified Auth users. `/staff`: sign in separately. Access checked on server; employee does not enter unrestricted admin table. | Read-only scopes; granular staff write permissions are not yet implemented. |
| Saved-cart recovery | `/account/preferences`: customer opts in. A verified account with unchanged nonempty cart after 24 hours can receive a reminder; never repeat for the same revision, max one reminder in seven days. Recheck consent/cart/email before send. | Requires approved HTTPS origin, email provider and CART_REMINDERS_ENABLED=true. No guest marketing. |
| Owner WhatsApp | New confirmed orders enqueue independent Meta template notification. `/admin/communications` shows actual queue/acceptance/review. | Owner consent and approved template with exactly two body parameters required; customer WhatsApp and delivery webhook not implemented. |
| Reverse logistics | `/admin/returns`: approved return for previously delivered order, measured parcel and warehouse approval. Worker requests Shiprocket reverse shipment + AWB + pickup. Track separate AWB; inventory cannot restore while reverse shipment outstanding; inspection remains required. Customer sees reverse status and refund status in account. | Requires verified provider credentials and approved warehouse. Partial/uncertain booking remains in review; no automatic retry, cancellation or credit note. |

## External integration configuration

New settings in `.env.example` are disabled by default. Add needed values privately to `.env.local`; the application never overwrites credentials. Meta owner alert uses `WHATSAPP_GRAPH_VERSION`, `WHATSAPP_PHONE_NUMBER_ID`, `WHATSAPP_ACCESS_TOKEN`, `OWNER_WHATSAPP_NUMBER`, `WHATSAPP_ORDER_TEMPLATE`, `WHATSAPP_TEMPLATE_LANGUAGE`, `OWNER_WHATSAPP_CONSENT=true`, `WHATSAPP_ENABLED=true`. Use an approved utility template whose two positional body parameters are order reference and INR total/payment method. Enable only after confirming recipient consent and real provider access. Use `CART_REMINDERS_ENABLED=true` only after verifying the production HTTPS origin and email sender. For reverse logistics, use `REVERSE_SHIPPING_ENABLED=true` plus the verified `RETURN_WAREHOUSE_*` details in the template. Warehouse information and charges must be approved. The worker does not submit a reverse shipment without measured-package approval.

Reference API contracts: https://apidocs.shiprocket.in/ (Wrapper API / Return); https://www.postman.com/meta/whatsapp-business-platform/request/o65u5m5/send-message-template-text (Meta WhatsApp template messages).

## Verification and unresolved items

129 local Node tests pass (including 11 added tests, some are static assertions). 128 TS/TSX files transpile without syntax errors. A generated XLSX was independently read with openpyxl, verifying numeric values and formula-like text stored as text. Full build and typechecking not verified: npm registry DNS unavailable, offline install failed ENOTCACHED for @supabase/ssr. No live credentials or transactions were used. The new migrations and rollback-only staging SQL (`tests/staging/coupons_bank.sql`) have not been executed; run against a disposable configured staging database before production. Existing storefront is preserved, no demo routes/data added. No new npm packages required. Customer WhatsApp, live bank feeds and multi-order settlement allocation, staff write permissions, credit notes and recovery of partial reverse bookings remain outstanding.
