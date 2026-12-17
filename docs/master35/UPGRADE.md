# Master 35 — upgrade (Windows CMD)

Extract `Pratap-Tools-Master-35.zip` into `C:\CURRENT-PROJECTS\pratap-ecom`. Root-ready: no
wrapping folder, no `.env.local`, no `node_modules`, no build cache.

```cmd
cd C:\CURRENT-PROJECTS\pratap-ecom

npm install

npm run db:migrate
npm test
npx tsc --noEmit
npx next build
npm start
```

`npm run db:migrate` applies **migrations 062 and 063**. The 61 you already have are recognised by
checksum and left alone.

## The launch dashboard migration mismatch is fixed

It expected 59 while the project had shipped 060 and 061, so a fully migrated workspace was
reported as behind. The expected version is no longer written by hand anywhere: it comes from a
generated manifest.

```cmd
node scripts\sync-migration-manifest.mjs
```

Run that after adding a migration. `node scripts\sync-migration-manifest.mjs --check` fails if it
is stale, and the test suite runs that check, so this cannot drift again.

## Getting from zero sellable products to a storefront

Your preflight showed 169 catalogue references and nothing to sell. **Admin → Commissioning**
is the guided path. It never invents a price, a tax rate or stock.

**Step 1 — create drafts.** Select references (search, or select all per brand) and create product
drafts in one action. A draft has no price and no stock, is inactive, and cannot be bought.
Repeating the action skips SKUs that already exist, so it is safe to re-run.

**Step 2 — supply commercial detail in Excel.**

```
Export sheet  ->  fill in Excel  ->  Import filled sheet
```

The sheet carries SKU, name, brand, model, category, HSN, GST %, MRP, selling price, stock and a
Status column saying what each row still needs. Prices are in rupees. GST is a percentage: 0, 0.5,
3, 5, 12, 18 or 28.

- A blank cell leaves the stored value alone, so the sheet can be filled in stages.
- A SKU that is not already a draft is reported back, never created.
- Bad values are reported per row with the spreadsheet line number.

**Step 3 — receive stock.** Stock arrives through **Admin → Supplier purchases**, which records
the supplier, the invoice, the lot and the landed cost.

**Step 4 — delivery and billing.** Your preflight showed zero delivery zones and unapproved
billing. Both are linked from the launch dashboard; neither can be filled in for you.

**Step 5 — publish.** Publication is refused for anything without a price, a valid HSN code, a GST
rate and received stock, and the refusal names which of those is missing per SKU.

## Supplier purchases

**Admin → Supplier purchases → New purchase.** One supplier invoice, any number of product lines.

- Pick an existing supplier or type a new one; it is created inline, once per name.
- Pick an existing product to replenish it — its saved HSN, GST, model and price fill in, so
  out-of-stock items never need recreating — or enter a new product.
- Per line: SKU, name, brand, category, model, HSN, GST, lot number, pieces, purchase price,
  freight, MRP, selling price, weight, warranty.
- Landed cost, GST and expected margin update as you type.
- The same supplier invoice number cannot be entered twice.
- **Save draft** keeps it; **Submit for approval** validates it first and names anything missing.

Approving a submitted purchase, in one transaction: creates any new product, receives the stock
into FIFO lots at landed cost, and publishes each product that is genuinely sellable. An approved
purchase is final — it cannot be reopened or edited, so it always matches the stock it created.

## Production payments

Unchanged and still disabled. A sandbox environment does not offer prepaid checkout to customers,
and the database refuses to create a sandbox order at all. Set `CASHFREE_PRODUCTION_APPROVED=true`
only after PNB bank verification and Cashfree merchant approval.
