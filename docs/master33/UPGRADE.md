# Master 33 — upgrade (Windows CMD)

Extract `Pratap-Tools-Master-33.zip` directly into `C:\CURRENT-PROJECTS\pratap-ecom`. The archive
is root-ready: no wrapping folder, no `.env.local`, no `node_modules`, no build cache. Your
existing `.env.local`, Git repository and deployment branch are untouched.

```cmd
cd C:\CURRENT-PROJECTS\pratap-ecom

npm install

npm run db:migrate
npm test
npx tsc --noEmit
npx next build
npm start
```

`npm run db:migrate` applies **migrations 059 and 060 only**. The 58 you already have are
recognised by checksum and left alone; the script refuses to run at all if any historical file has
changed.

## What the two new migrations do

**059 — `launch_readiness_detail()`**
A second, additive readiness function. It does not modify `launch_readiness()`. Until it is
applied, the new rows on the launch dashboard read "not available until migration 059 is applied"
rather than falsely reporting ready.

**060 — payment environment isolation**
Adds `payment_provider`, `payment_environment` and `payment_evidence` to `orders`, and installs
database triggers so an order recorded as `sandbox` cannot produce an invoice, a shipment, a
finance entry or a print job. Existing orders keep `payment_environment='none'`, which the
triggers ignore — nothing historical is reclassified or inferred.

## Cashfree sandbox, when you are ready to test a payment

Add to `.env.local`:

```
CASHFREE_CHECKOUT_ENABLED=true
CASHFREE_SANDBOX_CLIENT_ID=<your sandbox client id>
CASHFREE_SANDBOX_CLIENT_SECRET=<your sandbox client secret>
CASHFREE_WEBHOOK_SECRET=<the secret shown in the Cashfree dashboard>
APP_ORIGIN=http://localhost:3000
```

Leave `CASHFREE_PRODUCTION_APPROVED=false`. Production needs live credentials **and** that flag
set to true, so it cannot switch on by accident; keep it false until PNB bank verification and
Cashfree merchant approval are complete.

Register the webhook in the Cashfree dashboard against
`https://<your-domain>/api/payments/cashfree/webhook`.

## Product photographs

```cmd
node --experimental-strip-types scripts\fetch-approved-photographs.mjs
```

Reports coverage by brand and writes `private-catalogue\MISSING_PHOTOGRAPHS_BY_BRAND.md`. It
downloads nothing in this mode.

To make a model downloadable, open `private-catalogue\image-sourcing-register.csv` and fill in two
columns for that row:

- `permission_confirmed` — how the use was approved, e.g. `confirmed by distributor 2026-12-02`
- `manufacturer_image_reference` — the **direct image URL**, ending in `.jpg`, `.png` or `.webp`

Then:

```cmd
npm install --no-save sharp
node --experimental-strip-types scripts\fetch-approved-photographs.mjs --fetch
```

Files land in `private-catalogue\approved-photographs\` named after the exact proposed SKU, with
`provenance.jsonl` recording source URL, SHA-256, size and the approval text. Upload that folder
through **Admin → Reference catalogue → bulk photograph upload**.

The script refuses to fetch a search link, refuses a row with no recorded approval, and refuses
anything that is not actually a JPEG, PNG or WebP. Exact-SKU matching is retained, so a photograph
is never attached to a model variant it does not belong to.

## Launch control centre

**Admin → Launch.** Every unfinished item opens a dialog stating what is missing, why it stops
you, which field is required, and a **Fix now** button that goes to that form. Blocking items are
separated from recommended ones, so a missing photograph never reads as "you cannot open".

## Verifying the storefront locally

```cmd
node tools\layout-harness\server.mjs
```

Serves fixture data on `http://127.0.0.1:54321` so the storefront renders without a Supabase
project. Point `NEXT_PUBLIC_SUPABASE_URL` at it in a scratch shell only. It is a rendering
harness: stock levels and the published subset are fixtures, and nothing it returns is business
data.
