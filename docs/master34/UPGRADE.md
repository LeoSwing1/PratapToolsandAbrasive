# Master 34 — upgrade (Windows CMD)

Extract `Pratap-Tools-Master-34.zip` directly into `C:\CURRENT-PROJECTS\pratap-ecom`. Root-ready:
no wrapping folder, no `.env.local`, no `node_modules`, no build cache. Your `.env.local`, Git
repository and deployment branch are untouched.

```cmd
cd C:\CURRENT-PROJECTS\pratap-ecom

npm install

npm run db:migrate
npm test
npx tsc --noEmit
npx next build
npm start
```

`npm run db:migrate` applies **migration 061 only**. The 60 you already have are recognised by
checksum and left alone.

## What 061 does

Refuses, in the database, to create any order whose payment environment is `sandbox`, and extends
the existing guards to inventory lot movements and owner alerts. It also adds
`orders.payment_verified_at`, stamped when provider evidence is read back and validated.

Nothing historical is reclassified: existing orders keep `payment_environment = 'none'`, which the
guards ignore.

## If your store sat on "Loading store…"

That was an unbounded database request. Every Supabase call now has a deadline, so an unreachable
database shows the honest "temporarily unavailable" state instead of loading forever.

To change it, add to `.env.local`:

```
SUPABASE_TIMEOUT_MS=8000
```

Values below 500ms or above 120000ms are ignored and the 8s default is used, so a typo cannot
switch the protection off. If you still see the loading screen for a long time, your Supabase
project is unreachable from that machine — check `NEXT_PUBLIC_SUPABASE_URL` and your connection.

## GST bills

**Owner:** Admin → **GST bills** (`/admin/billing/gst-bills`). Every issued tax invoice with its
CGST/SGST/IGST split, filterable by return period or financial year, with **Export CSV** for
filing. Each row links to its order and to the branded PDF.

**Customer:** the same branded invoice downloads from the order tracking page, the payment result
screen and the account page. No registration is required — guest order tracking serves it after
the order number and mobile are confirmed.

The invoice shows the business logo, registered name, address, contact and GSTIN; the customer's
billing and shipping addresses and GSTIN where applicable; brand, model, SKU, HSN, quantity and
price per line; the applicable GST rate with CGST/SGST or IGST; discounts, shipping, totals and
the amount in words; the payment reference and status; and the thank-you message.

Invoice numbering, rates and prices come from the invoice's immutable snapshot, so a reprint of an
old invoice always reproduces what was actually charged.

## Cashfree

Unchanged from Master 33, with one correction: **a sandbox environment no longer offers prepaid
checkout to customers.** Sandbox is for the owner payment lab. Your storefront shows COD until
production is approved.

```
CASHFREE_CHECKOUT_ENABLED=true
CASHFREE_CLIENT_ID=<live client id>
CASHFREE_CLIENT_SECRET=<live client secret>
CASHFREE_WEBHOOK_SECRET=<from the Cashfree dashboard>
CASHFREE_PRODUCTION_APPROVED=false
APP_ORIGIN=https://<your-domain>
```

Set `CASHFREE_PRODUCTION_APPROVED=true` only after PNB bank verification and Cashfree merchant
approval are complete.

## Product photographs

```cmd
node --experimental-strip-types scripts\fetch-approved-photographs.mjs
```

Reports coverage by brand and writes `private-catalogue\MISSING_PHOTOGRAPHS_BY_BRAND.md`. Fill
`permission_confirmed` and a direct image URL in `manufacturer_image_reference` for a model, then
re-run with `--fetch`. Search links are never fetched.
