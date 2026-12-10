# Transaction integrity continuation — master.12

Base: Pratap-Tools-Master-Merchant-Readiness.zip. No previous migration file was edited. Client catalogue and merchant materials retained privately. Existing environment credentials are not included or changed. Owner and PackerDispatchStock remain the only internal roles.

## Migration 045 — FIFO stock lots

- Locks the products table during the opening-balance initialization. Existing positive stock becomes an opening lot with unknown purchase cost (never infer historic receipt consumption or use current product cost).
- `products.stock` remains the existing available quantity used by checkout and storefront. A transactional trigger mirrors every actual stock mutation into lots and immutable movement records; checks aggregate remaining quantity against the product balance before and after a movement. Product row locking serializes stock changes. This is not a second independently editable inventory.
- Approved receipts produce one lot linked to receipt, purchase cost excluding GST, purchase GST rate and tax classification. FIFO ordering is actual recorded receiving time, not a backdated supplier purchase date. A new online reservation allocates earliest available lots. Unpaid cancellation restores exact reserved lots and prevents double release. Existing historical reservations without allocations and unlinked positive adjustments/returns create unpriced lots; returns are not assigned invented costs.
- Existing `place_order`, `review_stock_receipt`, `release_unpaid_order` signatures preserved. Their transaction bodies extend the stock update with narrowly scoped source/reference context. Existing checkout replay continues to use the same functions. No opening quantity or invoice modification.
- Private `inventory_lot_health` and `inventory_order_costs` owner-authorized RPCs; `/admin/inventory/lots` displays latest 500 lots and latest 500 invoiced lines in date range. Known purchase value is ex purchase GST. The cost report excludes shipping and COD collections, withholds margin for lines with unknown cost or a return request. Not net profit or complete COGS accounting; cannot infer recoverability of purchase GST, expenses, return losses or pre-migration costs.
- Product deletion with linked lots is restricted by foreign keys to preserve audit history; deactivate products instead.
- Required: disposable staging SQL execution before applying to production. Stop workers, back up database, verify balances, test concurrent checkout and release. Existing migrations remain unchanged.

## Cashfree sandbox

Local command-only provider adapter `cashfree:sandbox` uses the documented sandbox API and version 2026-01-01. Existing Razorpay checkout remains unchanged. It creates a sandbox order/payment session, creates a local ignored HTML launcher for the official Cashfree JS SDK in sandbox mode, retrieves provider evidence, requests one full sandbox refund per test attempt, and reads settlement reconciliation pages by ID. Order/refund request keys derive from the same stable UUID. Duplicate refund requests inspect existing provider refund list first; pending/failed states are never success. IDs and amounts checked, unsafe numeric identifiers rejected; no customer details/bank account data emitted by settlement parser. No live payment, database, bank or order mutation. SDK launcher may require an allowed sandbox origin; actual sandbox account and SDK verification pending. The CLI requires explicit opt-in and `--confirm-sandbox`; blocks production and hosted environments. No automatic retries on uncertain POST; inspect the same attempt.

Cashfree production checkout, signed webhook route, provider-per-order routing, live recovery, partial/live refunds and live settlement ledger are still pending. Merchant KYC stays provider-confirmation based. Do not switch providers or send real charges.

## Retail preparation

`/admin/retail-quote` reads approved offline prices and available stock, verifies HSN/GST/MRP, and calculates tax-inclusive line totals in integer paise. Owner only. It does not reserve stock, record payment, complete a sale, generate a tax invoice or print a receipt. POS completion must integrate statutory invoice numbering, channel separation, refunds, auditable manual payment records and shared lot allocation. No false offline orders.

## Catalogue, shipping and printing

All 169 candidates, updated manufacturer mappings and review associations retained; do not fabricate online prices, HSN, inventory or photograph-model mappings. Live Shiprocket shipment/return/settlement and physical printer commissioning are unchanged and require actual provider accounts and hardware. No remote deployment performed. Private-preview transaction guards retained.
